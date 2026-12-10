// swingctl mcp — a local Model Context Protocol server on stdin/stdout, so an agent
// (Claude Code, Claude Desktop, any MCP client) can analyze swing videos and reason
// about the measurements. Everything runs on this Mac: the video is read from disk,
// measured here, and only numbers go back to the agent. Nothing is uploaded.
//
//   swingctl mcp            serve (configure the client with command "swingctl", args ["mcp"])
//   swingctl mcp --tools    list the tools and exit
import Foundation
import SwingAgent
import SwingKit

let swingctlVersion = "1.1.0"

func runMCP(_ args: [String]) -> Never {
    let server = AgentToolbox.server(version: swingctlVersion) { url, view in
        try await SwingAnalyzer.analyze(url: url, view: view)
    }

    if args.contains("--tools") {
        for tool in server.tools {
            print("\(tool.name)\n    \(tool.description)\n")
        }
        exit(0)
    }

    // stdout carries protocol messages only — one JSON object per line. Each message is
    // answered on its own task so a long analysis doesn't hold up a ping.
    let inFlight = DispatchGroup()
    let output = NSLock()
    while let line = readLine(strippingNewline: true) {
        inFlight.enter()
        Task {
            if let reply = await server.handle(line: line) {
                output.withLock {
                    FileHandle.standardOutput.write(Data((reply + "\n").utf8))
                }
            }
            inFlight.leave()
        }
    }
    inFlight.wait()
    exit(0)
}
