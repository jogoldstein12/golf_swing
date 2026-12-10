// A minimal Model Context Protocol server: JSON-RPC 2.0 over a line-delimited stream,
// exposing tools only. Transport-agnostic — feed it one message, get back the reply (or
// nil for a notification) — so the whole protocol surface is unit-testable without a
// process or a pipe. `swingctl mcp` wires it to stdin/stdout.
import Foundation

/// A failure the calling agent can act on (bad argument, unreadable file). Reported in
/// the tool result with `isError`, not as a protocol error, so the model sees the text.
public struct ToolError: Error, LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public struct AgentTool: Sendable {
    public let name: String
    public let title: String
    public let description: String
    /// JSON Schema for the arguments object.
    public let inputSchema: JSONValue
    /// False when the tool writes a file (only `analyze_swing`, which saves a report).
    public let readOnly: Bool
    /// Returns the structured result — always a JSON object.
    public let handler: @Sendable (JSONValue) async throws -> JSONValue

    public init(name: String, title: String, description: String, inputSchema: JSONValue,
                readOnly: Bool = true, handler: @escaping @Sendable (JSONValue) async throws -> JSONValue) {
        self.name = name; self.title = title; self.description = description
        self.inputSchema = inputSchema; self.readOnly = readOnly; self.handler = handler
    }

    var definition: JSONValue {
        [
            "name": .string(name),
            "title": .string(title),
            "description": .string(description),
            "inputSchema": inputSchema,
            "annotations": [
                "title": .string(title),
                "readOnlyHint": .bool(readOnly),
                "destructiveHint": false,
                "idempotentHint": true,
                // Every tool works on local files and arithmetic; none reaches a network.
                "openWorldHint": false,
            ],
        ]
    }
}

public struct MCPServer: Sendable {
    /// Protocol revisions this server speaks, newest first.
    public static let supportedProtocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    public let name: String
    public let title: String
    public let version: String
    public let instructions: String
    public let tools: [AgentTool]

    public init(name: String, title: String, version: String, instructions: String, tools: [AgentTool]) {
        self.name = name; self.title = title; self.version = version
        self.instructions = instructions; self.tools = tools
    }

    private enum Code {
        static let parseError = -32700, invalidRequest = -32600, methodNotFound = -32601, invalidParams = -32602
    }

    /// Handles one line from the client. Returns the line to write back, or nil when the
    /// message needs no reply (a notification, or a response to something we sent).
    public func handle(line: String) async -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let message = JSONValue.parse(Data(trimmed.utf8)) else {
            return Self.error(id: .null, code: Code.parseError, message: "Parse error").serialized()
        }
        // JSON-RPC batches were part of the 2025-03-26 revision; answer them if sent.
        if case .array(let batch) = message {
            guard !batch.isEmpty else {
                return Self.error(id: .null, code: Code.invalidRequest, message: "Empty batch").serialized()
            }
            var replies: [JSONValue] = []
            for item in batch {
                if let reply = await handle(message: item) { replies.append(reply) }
            }
            return replies.isEmpty ? nil : JSONValue.array(replies).serialized()
        }
        return await handle(message: message)?.serialized()
    }

    func handle(message: JSONValue) async -> JSONValue? {
        guard case .object(let object) = message else {
            return Self.error(id: .null, code: Code.invalidRequest, message: "Invalid request")
        }
        let id = object["id"]
        guard let method = object["method"]?.stringValue else {
            // A response to a request of ours (we send none) — nothing to answer. Anything
            // else with an id and no method is malformed.
            if object["result"] != nil || object["error"] != nil { return nil }
            return Self.error(id: id ?? .null, code: Code.invalidRequest, message: "Invalid request")
        }
        // No id = notification: act if relevant, never reply.
        guard let id, !id.isNull else { return nil }
        let params = object["params"] ?? .object([:])

        switch method {
        case "initialize":
            let requested = params["protocolVersion"]?.stringValue
            let agreed = requested.flatMap { Self.supportedProtocolVersions.contains($0) ? $0 : nil }
                ?? Self.supportedProtocolVersions[0]
            return Self.result(id: id, [
                "protocolVersion": .string(agreed),
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": .string(name), "title": .string(title), "version": .string(version)],
                "instructions": .string(instructions),
            ])
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            return Self.result(id: id, ["tools": .array(tools.map(\.definition))])
        case "tools/call":
            guard let toolName = params["name"]?.stringValue else {
                return Self.error(id: id, code: Code.invalidParams, message: "tools/call needs a tool name")
            }
            guard let tool = tools.first(where: { $0.name == toolName }) else {
                return Self.error(id: id, code: Code.invalidParams, message: "Unknown tool: \(toolName)")
            }
            let arguments = params["arguments"] ?? .object([:])
            guard arguments.objectValue != nil else {
                return Self.error(id: id, code: Code.invalidParams, message: "Tool arguments must be an object")
            }
            return Self.result(id: id, await call(tool, arguments))
        default:
            return Self.error(id: id, code: Code.methodNotFound, message: "Method not found: \(method)")
        }
    }

    private func call(_ tool: AgentTool, _ arguments: JSONValue) async -> JSONValue {
        do {
            let structured = try await tool.handler(arguments)
            return [
                "content": [["type": "text", "text": .string(structured.serialized())]],
                "structuredContent": structured,
                "isError": false,
            ]
        } catch {
            let message = (error as? ToolError)?.message ?? error.localizedDescription
            return ["content": [["type": "text", "text": .string(message)]], "isError": true]
        }
    }

    static func result(id: JSONValue, _ result: JSONValue) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: JSONValue, code: Int, message: String) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .int(code), "message": .string(message)]]
    }
}

// MARK: - Arguments and schemas

/// Typed access to a tool's arguments, with errors the calling agent can correct.
public struct ToolArguments {
    public let raw: JSONValue
    public init(_ raw: JSONValue) { self.raw = raw }

    public func string(_ key: String) throws -> String {
        guard let value = raw[key]?.stringValue, !value.isEmpty else {
            throw ToolError("Missing required text argument \"\(key)\".")
        }
        return value
    }

    public func optionalString(_ key: String) -> String? {
        raw[key]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }

    public func number(_ key: String) throws -> Double {
        guard let value = raw[key]?.doubleValue, value.isFinite else {
            throw ToolError("Missing required number argument \"\(key)\".")
        }
        return value
    }

    public func optionalNumber(_ key: String) throws -> Double? {
        guard let value = raw[key], !value.isNull else { return nil }
        guard let number = value.doubleValue, number.isFinite else {
            throw ToolError("Argument \"\(key)\" must be a number.")
        }
        return number
    }

    public func integer(_ key: String) throws -> Int {
        guard let value = raw[key]?.intValue else {
            throw ToolError("Missing required whole-number argument \"\(key)\".")
        }
        return value
    }

    public func optionalInteger(_ key: String) throws -> Int? {
        guard let value = raw[key], !value.isNull else { return nil }
        guard let int = value.intValue else { throw ToolError("Argument \"\(key)\" must be a whole number.") }
        return int
    }

    public func array(_ key: String) throws -> [JSONValue] {
        guard let value = raw[key]?.arrayValue else {
            throw ToolError("Missing required list argument \"\(key)\".")
        }
        return value
    }
}

public enum Schema {
    public static func object(_ properties: [String: JSONValue], required: [String] = []) -> JSONValue {
        [
            "type": "object",
            "properties": .object(properties),
            "required": .array(required.map(JSONValue.string)),
            "additionalProperties": false,
        ]
    }

    public static func string(_ description: String, oneOf values: [String]? = nil) -> JSONValue {
        var schema: [String: JSONValue] = ["type": "string", "description": .string(description)]
        if let values { schema["enum"] = .array(values.map(JSONValue.string)) }
        return .object(schema)
    }

    public static func number(_ description: String) -> JSONValue {
        ["type": "number", "description": .string(description)]
    }

    public static func integer(_ description: String) -> JSONValue {
        ["type": "integer", "description": .string(description)]
    }

    public static func array(_ description: String, items: JSONValue) -> JSONValue {
        ["type": "array", "description": .string(description), "items": items]
    }
}
