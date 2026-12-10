// The MCP protocol surface: JSON-RPC framing, version negotiation, tool listing and the
// shape of tool results — exercised without a process or a pipe.
import XCTest
@testable import SwingAgent
import SwingKit

final class MCPServerTests: XCTestCase {

    private let echo = AgentTool(
        name: "echo", title: "Echo", description: "Returns its arguments.",
        inputSchema: Schema.object(["text": Schema.string("Anything.")], required: ["text"])
    ) { raw in
        let text = try ToolArguments(raw).string("text")
        if text == "boom" { throw ToolError("That input isn't allowed.") }
        return ["echo": .string(text)]
    }

    private var server: MCPServer {
        MCPServer(name: "test", title: "Test", version: "9.9.9", instructions: "Be kind.", tools: [echo])
    }

    private func send(_ json: String, to server: MCPServer? = nil) async -> JSONValue? {
        let reply = await (server ?? self.server).handle(line: json)
        XCTAssertFalse(reply?.contains("\n") ?? false, "a reply must be a single line")
        return reply.flatMap { JSONValue.parse(Data($0.utf8)) }
    }

    // MARK: - Lifecycle

    func testInitializeEchoesASupportedVersionAndDescribesTheServer() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"c","version":"1"}}}"#)
        XCTAssertEqual(reply?["jsonrpc"], "2.0")
        XCTAssertEqual(reply?["id"], 1)
        let result = reply?["result"]
        XCTAssertEqual(result?["protocolVersion"], "2025-03-26")
        XCTAssertEqual(result?["serverInfo"]?["name"], "test")
        XCTAssertEqual(result?["serverInfo"]?["version"], "9.9.9")
        XCTAssertEqual(result?["instructions"], "Be kind.")
        XCTAssertNotNil(result?["capabilities"]?["tools"])
        XCTAssertNil(result?["capabilities"]?["resources"], "only tools are offered")
    }

    func testInitializeOffersItsNewestVersionForAnUnknownOne() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}"#)
        XCTAssertEqual(reply?["result"]?["protocolVersion"]?.stringValue, MCPServer.supportedProtocolVersions[0])
    }

    func testNotificationsGetNoReply() async {
        let initialized = await send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(initialized)
        let cancelled = await send(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":3}}"#)
        XCTAssertNil(cancelled)
        let blank = await send("   ")
        XCTAssertNil(blank)
        let strayResponse = await send(#"{"jsonrpc":"2.0","id":4,"result":{}}"#)
        XCTAssertNil(strayResponse)
    }

    func testPing() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":"p-1","method":"ping"}"#)
        XCTAssertEqual(reply?["id"], "p-1", "string ids are echoed as strings")
        XCTAssertEqual(reply?["result"], [:])
    }

    // MARK: - Errors

    func testProtocolErrors() async {
        let parse = await send("{not json")
        XCTAssertEqual(parse?["error"]?["code"], -32700)
        XCTAssertEqual(parse?["id"], .null)

        let method = await send(#"{"jsonrpc":"2.0","id":2,"method":"resources/list"}"#)
        XCTAssertEqual(method?["error"]?["code"], -32601)
        XCTAssertEqual(method?["id"], 2)

        let noMethod = await send(#"{"jsonrpc":"2.0","id":2}"#)
        XCTAssertEqual(noMethod?["error"]?["code"], -32600)

        let unknownTool = await send(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"nope","arguments":{}}}"#)
        XCTAssertEqual(unknownTool?["error"]?["code"], -32602)
        XCTAssertTrue(unknownTool?["error"]?["message"]?.stringValue?.contains("nope") ?? false)

        let badArguments = await send(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"echo","arguments":[1]}}"#)
        XCTAssertEqual(badArguments?["error"]?["code"], -32602)

        let noName = await send(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{}}"#)
        XCTAssertEqual(noName?["error"]?["code"], -32602)
    }

    // MARK: - Tools

    func testToolsListCarriesSchemaAndAnnotations() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":5,"method":"tools/list"}"#)
        let tools = reply?["result"]?["tools"]?.arrayValue
        XCTAssertEqual(tools?.count, 1)
        let tool = tools?.first
        XCTAssertEqual(tool?["name"], "echo")
        XCTAssertEqual(tool?["inputSchema"]?["type"], "object")
        XCTAssertEqual(tool?["inputSchema"]?["required"], ["text"])
        XCTAssertEqual(tool?["annotations"]?["readOnlyHint"], true)
        XCTAssertEqual(tool?["annotations"]?["openWorldHint"], false)
    }

    func testToolCallReturnsTextAndMatchingStructuredContent() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"echo","arguments":{"text":"hi"}}}"#)
        let result = reply?["result"]
        XCTAssertEqual(result?["isError"], false)
        XCTAssertEqual(result?["structuredContent"], ["echo": "hi"])
        let text = result?["content"]?.arrayValue?.first?["text"]?.stringValue ?? ""
        XCTAssertEqual(JSONValue.parse(Data(text.utf8)), ["echo": "hi"])
        XCTAssertEqual(result?["content"]?.arrayValue?.first?["type"], "text")
    }

    /// A tool failure is a RESULT the model can read and correct, not a protocol error.
    func testToolFailureIsReportedInTheResult() async {
        let reply = await send(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"echo","arguments":{"text":"boom"}}}"#)
        XCTAssertNil(reply?["error"])
        XCTAssertEqual(reply?["result"]?["isError"], true)
        XCTAssertEqual(reply?["result"]?["content"]?.arrayValue?.first?["text"], "That input isn't allowed.")
        XCTAssertNil(reply?["result"]?["structuredContent"])

        let missing = await send(#"{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"echo"}}"#)
        XCTAssertEqual(missing?["result"]?["isError"], true)
        XCTAssertTrue(missing?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue?.contains("text") ?? false)
    }

    func testBatchAnswersRequestsAndSkipsNotifications() async {
        let reply = await send(#"[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"notifications/initialized"},{"jsonrpc":"2.0","id":2,"method":"ping"}]"#)
        XCTAssertEqual(reply?.arrayValue?.count, 2)
        XCTAssertEqual(reply?.arrayValue?.map { $0["id"] }, [1, 2])
        let onlyNotifications = await send(#"[{"jsonrpc":"2.0","method":"notifications/initialized"}]"#)
        XCTAssertNil(onlyNotifications)
        let empty = await send("[]")
        XCTAssertEqual(empty?["error"]?["code"], -32600)
    }

    // MARK: - JSON values

    func testJSONValueRoundTripsAndKeepsIntegersWhole() {
        let value: JSONValue = ["a": 1, "b": 1.5, "c": "x", "d": [true, nil], "e": ["k": -3]]
        XCTAssertEqual(JSONValue.parse(Data(value.serialized().utf8)), value)
        XCTAssertEqual(value.serialized(), #"{"a":1,"b":1.5,"c":"x","d":[true,null],"e":{"k":-3}}"#)
        XCTAssertEqual(JSONValue.number(15.0), .int(15))
        XCTAssertEqual(JSONValue.number(15.484, places: 2), .double(15.48))
        XCTAssertEqual(JSONValue.number(.nan), .null)
        XCTAssertEqual(JSONValue.double(.infinity).serialized(), "null")
        XCTAssertEqual(JSONValue.double(3.0).intValue, 3)
        XCTAssertNil(JSONValue.double(3.5).intValue)
        XCTAssertEqual(JSONValue.string("a/b").serialized(), #""a/b""#)
    }

    // MARK: - The real toolbox

    func testToolboxDefinitionsAreWellFormed() {
        let tools = AgentToolbox.tools(analyze: { _, _ in Sample.report() })
        XCTAssertEqual(Set(tools.map(\.name)).count, tools.count, "tool names must be unique")
        XCTAssertEqual(tools.first?.name, "analyze_swing")
        for tool in tools {
            XCTAssertNotNil(tool.name.range(of: "^[a-z][a-z_]*$", options: .regularExpression), tool.name)
            XCTAssertGreaterThan(tool.description.count, 40, tool.name)
            XCTAssertEqual(tool.inputSchema["type"], "object", tool.name)
            let properties = tool.inputSchema["properties"]?.objectValue ?? [:]
            for required in tool.inputSchema["required"]?.arrayValue ?? [] {
                XCTAssertNotNil(properties[required.stringValue ?? ""], "\(tool.name): required \(required) has no schema")
            }
            for (key, property) in properties {
                XCTAssertFalse(property["description"]?.stringValue?.isEmpty ?? true, "\(tool.name).\(key) needs a description")
            }
        }
        // Only the analysis writes anything (the saved report).
        XCTAssertEqual(tools.filter { !$0.readOnly }.map(\.name), ["analyze_swing"])
    }

    /// Without an analyzer (no Vision on this host) the analysis tool isn't offered at
    /// all, rather than offered and failing.
    func testAnalysisToolIsOfferedOnlyWhenTheHostCanAnalyze() {
        XCTAssertFalse(AgentToolbox.tools(analyze: nil).contains { $0.name == "analyze_swing" })
        XCTAssertEqual(AgentToolbox.tools(analyze: nil).count, 13)
        let server = AgentToolbox.server(version: "1.0.0", analyze: nil)
        XCTAssertEqual(server.name, "swing-through")
        XCTAssertTrue(server.instructions.contains("never uploaded"))
    }
}
