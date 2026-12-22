import XCTest

@testable import kinhin

/// The MCP protocol surface: framing, the handshake, `tools/list`,
/// `tools/call` and the error contract. Tool handlers are injected, so
/// nothing here touches the daemon, the Keychain, the config, or the network.
final class MCPCommandTests: XCTestCase {
    // MARK: - test doubles

    /// Returns the arguments as the payload (or `{}` when none) — enough to
    /// prove the plumbing without any real command behavior.
    private static let echo = MCPTool(
        name: "echo",
        description: "Echoes the call's arguments back (test double).",
        inputSchema: MCPTool.InputSchema(),
        run: { arguments in arguments ?? Data("{}".utf8) }
    )

    private func server(tools: [MCPTool] = [MCPCommandTests.echo]) -> MCPServer {
        MCPServer(tools: tools)
    }

    private func handle(_ line: String, tools: [MCPTool] = [MCPCommandTests.echo]) async throws -> [String: Any] {
        let response = await server(tools: tools).handle(line)
        let text = try XCTUnwrap(response, "a request with an id must be answered")
        let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
        return try XCTUnwrap(object as? [String: Any])
    }

    // MARK: - handshake

    func testInitializeEchoesTheClientVersionAndIdentifiesTheServer() async throws {
        let response = try await handle(
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{}}}"#
        )
        XCTAssertEqual(response["jsonrpc"] as? String, "2.0")
        XCTAssertEqual(response["id"] as? Int, 1)
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2024-11-05")
        let info = try XCTUnwrap(result["serverInfo"] as? [String: Any])
        XCTAssertEqual(info["name"] as? String, "kinhin")
        XCTAssertNotNil(result["capabilities"] as? [String: Any])
        let instructions = try XCTUnwrap(result["instructions"] as? String)
        XCTAssertTrue(instructions.contains("reset"), "the safety contract must travel with the handshake")
    }

    func testInitializeWithoutAClientVersionFallsBackToTheServers() async throws {
        let response = try await handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, MCPServer.protocolVersion)
    }

    func testPingAnswersAnEmptyResult() async throws {
        let response = try await handle(#"{"jsonrpc":"2.0","id":"p","method":"ping"}"#)
        XCTAssertEqual(response["id"] as? String, "p")
        XCTAssertNotNil(response["result"] as? [String: Any])
    }

    // MARK: - tools/list

    func testToolsListAdvertisesEachToolWithItsSchema() async throws {
        let response = try await handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        let tools = try XCTUnwrap(result["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.count, 1)
        XCTAssertEqual(tools[0]["name"] as? String, "echo")
        XCTAssertFalse((tools[0]["description"] as? String ?? "").isEmpty)
        let schema = try XCTUnwrap(tools[0]["inputSchema"] as? [String: Any])
        XCTAssertEqual(schema["type"] as? String, "object")
    }

    func testShippedRegistryIsUniqueWellFormedAndKeepsDangerOut() {
        let names = MCPTool.all.map(\.name)
        // Pinned so the advertised surface can't silently change.
        XCTAssertEqual(
            names,
            [
                "status", "doctor", "setup_status", "runtimes", "auth_status", "pipeline", "jobs", "logs",
                "heal_status",
                "pause", "resume", "stop", "daemon_install",
            ])
        XCTAssertEqual(Set(names).count, names.count, "tool names must be unique")
        for tool in MCPTool.all {
            XCTAssertFalse(tool.description.isEmpty, "\(tool.name) needs a description agents can act on")
            XCTAssertEqual(tool.inputSchema.type, "object")
        }
        // The safety contract: irreversible, secret-bearing or blocking work
        // is never reachable through the server.
        // Approving a healing fix stays with a person.
        for forbidden in [
            "reset", "cleanup", "start", "watch", "auth_set", "daemon_uninstall", "heal_approve", "heal_dismiss",
        ] {
            XCTAssertFalse(names.contains(forbidden), "\(forbidden) must not be exposed over MCP")
        }
    }

    // MARK: - tools/call

    func testToolsCallReturnsThePayloadAsTextContent() async throws {
        let response = try await handle(
            #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"echo","arguments":{"note":"hi"}}}"#
        )
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["isError"] as? Bool, false)
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertTrue((content[0]["text"] as? String ?? "").contains("hi"))
    }

    func testFailingToolAnswersIsErrorInBandNotAProtocolError() async throws {
        let failing = MCPTool(
            name: "boom",
            description: "Always fails (test double).",
            inputSchema: MCPTool.InputSchema(),
            run: { _ in throw MCPToolError("cannot do that") }
        )
        let response = try await handle(
            #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"boom"}}"#, tools: [failing])
        XCTAssertNil(response["error"], "a failed tool call is content, not a JSON-RPC error")
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["isError"] as? Bool, true)
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        XCTAssertTrue((content[0]["text"] as? String ?? "").contains("cannot do that"))
    }

    func testUnknownToolIsInvalidParams() async throws {
        let response = try await handle(
            #"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"nope"}}"#)
        let error = try XCTUnwrap(response["error"] as? [String: Any])
        XCTAssertEqual(error["code"] as? Int, -32602)
        XCTAssertTrue((error["message"] as? String ?? "").contains("nope"))
    }

    func testToolsCallWithoutANameIsInvalidParams() async throws {
        let response = try await handle(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{}}"#)
        let error = try XCTUnwrap(response["error"] as? [String: Any])
        XCTAssertEqual(error["code"] as? Int, -32602)
    }

    // MARK: - protocol errors and notifications

    func testUnknownMethodIsMethodNotFound() async throws {
        let response = try await handle(#"{"jsonrpc":"2.0","id":7,"method":"resources/list"}"#)
        let error = try XCTUnwrap(response["error"] as? [String: Any])
        XCTAssertEqual(error["code"] as? Int, -32601)
    }

    func testMalformedLineGetsParseErrorWithNullId() async throws {
        let response = try await handle("{not json")
        XCTAssertTrue(response["id"] is NSNull, "an unparseable message has no id to answer")
        let error = try XCTUnwrap(response["error"] as? [String: Any])
        XCTAssertEqual(error["code"] as? Int, -32700)
    }

    func testNotificationGetsNoAnswer() async {
        let response = await server().handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(response)
    }

    func testBlankLinesGetNoAnswer() async {
        let server = self.server()
        let empty = await server.handle("")
        XCTAssertNil(empty)
        let spaces = await server.handle("   ")
        XCTAssertNil(spaces)
    }

    func testResponseIsOneCompactLineWithSortedKeys() async throws {
        let response = await server().handle(#"{"jsonrpc":"2.0","id":9,"method":"ping"}"#)
        let text = try XCTUnwrap(response)
        XCTAssertFalse(text.contains("\n"), "the stdio transport is one message per line")
        XCTAssertTrue(text.hasPrefix(#"{"id":9,"jsonrpc":"2.0","result":{}}"#), "got: \(text)")
    }

    // MARK: - hostile input

    private func handleRaw(_ line: String, tools: [MCPTool] = [MCPCommandTests.echo]) async throws -> [String: Any]? {
        guard let response = await server(tools: tools).handle(line) else { return nil }
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
    }

    private func errorCode(_ response: [String: Any]?) -> Int? {
        (response?["error"] as? [String: Any])?["code"] as? Int
    }

    private func text(of response: [String: Any]?) throws -> String {
        let result = try XCTUnwrap(response?["result"] as? [String: Any])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        return try XCTUnwrap(content.first?["text"] as? String)
    }

    private func tool(_ name: String = "t", run: @escaping @Sendable (Data?) async throws -> Data) -> MCPTool {
        MCPTool(name: name, description: "test", inputSchema: MCPTool.InputSchema(), run: run)
    }

    func testToolOutputCarryingForgeTextIsSanitizedAndRedacted() async throws {
        let hostile = tool { _ in
            let job = "build\u{1B}]0;x\u{07}\u{9B}31m token=ghp_" + String(repeating: "a", count: 36)
            return try JSONSerialization.data(withJSONObject: ["jobs": [["name": job]], "n": 1])
        }
        let response = try await handleRaw(
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"t"}}"#, tools: [hostile])
        let payload = try text(of: response)
        XCTAssertFalse(payload.contains("\u{1B}") || payload.contains("\u{9B}") || payload.contains("\u{07}"))
        XCTAssertFalse(payload.contains("ghp_aaaa"), payload)
        let object = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any]
        XCTAssertEqual(object?["n"] as? Int, 1, "still valid JSON with its other fields")
    }

    func testCleanPayloadKeepsItsExactBytes() async throws {
        let clean = tool { _ in Data("{\n  \"a\" : 1.0\n}".utf8) }
        let response = try await handleRaw(
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"t"}}"#, tools: [clean])
        XCTAssertEqual(try text(of: response), "{\n  \"a\" : 1.0\n}")
    }

    func testToolErrorTextIsSanitized() async throws {
        let failing = tool { _ in throw MCPToolError("forge said \u{1B}[31mno\u{9D}0;t\u{9C}") }
        let response = try await handleRaw(
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"t"}}"#, tools: [failing])
        XCTAssertEqual(try text(of: response), "forge said no")
    }

    func testArgumentTypeConfusionIsAnInBandErrorNotACrash() async throws {
        for limit in [
            #""5""#, "5.5", "1e999", "1e300", "-1e300", "true", "null", "[1]", #"{"a":1}"#, "9223372036854775808",
        ] {
            let line =
                #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"logs","arguments":{"limit":\#(limit)}}}"#
            let response = try await handleRaw(line, tools: MCPTool.all)
            XCTAssertNotNil(response, limit)
            if let result = response?["result"] as? [String: Any], limit != "null" {
                XCTAssertEqual(result["isError"] as? Bool, true, "limit \(limit)")
            }
        }
    }

    func testArgumentsThatAreNotAnObjectAreRejected() async throws {
        for arguments in ["[]", "null", #""x""#, "5", "true", "[1,2]"] {
            let line =
                #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"logs","arguments":\#(arguments)}}"#
            let response = try await handleRaw(line, tools: MCPTool.all)
            XCTAssertNotNil(response, arguments)
        }
    }

    func testControlCharactersInVMAndJobArgumentsAreHandled() async throws {
        let line =
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"pipeline","arguments":{"vm":"a\u001b[2Jb","job":"\u009b\u0000"}}}"#
        let response = try await handleRaw(line, tools: MCPTool.all)
        let payload = try text(of: response)
        XCTAssertFalse(payload.contains("\u{1B}") || payload.contains("\u{9B}"))
    }

    func testDepthBombIsRejectedWithoutParsing() async throws {
        let bomb = String(repeating: "[", count: 200_000) + String(repeating: "]", count: 200_000)
        let bombResponse = try await handleRaw(bomb)
        XCTAssertEqual(errorCode(bombResponse), -32600)
        let nested = String(repeating: #"{"a":"#, count: 100_000) + "1" + String(repeating: "}", count: 100_000)
        let nestedResponse = try await handleRaw(nested)
        XCTAssertEqual(errorCode(nestedResponse), -32600)
        // Brackets inside strings are not nesting.
        let quoted =
            #"{"jsonrpc":"2.0","id":1,"method":"ping","x":"\"#
            + "\"[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[\"}"
        let quotedResponse = try await handleRaw(quoted)
        XCTAssertNotNil(quotedResponse?["result"])
    }

    func testNonObjectTopLevelAndBatchesAreInvalidRequests() async throws {
        for line in ["[]", "5", #""x""#, "null", "true", #"[{"jsonrpc":"2.0","id":1,"method":"ping"}]"#, "{", "\u{0}"] {
            let response = try await handleRaw(line)
            XCTAssertTrue(errorCode(response) == -32600 || errorCode(response) == -32700, line)
        }
    }

    func testObjectArrayAndBooleanIdsAreRejectedNotEchoed() async throws {
        for id in [#"{"a":1}"#, "[1]", "true"] {
            let response = try await handleRaw(#"{"jsonrpc":"2.0","id":\#(id),"method":"ping"}"#)
            XCTAssertEqual(errorCode(response), -32600, id)
            XCTAssertTrue(response?["id"] is NSNull)
        }
        for id in ["1", "1.5", #""s""#] {
            let response = try await handleRaw(#"{"jsonrpc":"2.0","id":\#(id),"method":"ping"}"#)
            XCTAssertNotNil(response?["result"], id)
        }
    }

    func testHugeNonsenseAndMethodNamesDoNotCrash() async throws {
        let huge = String(repeating: "x", count: 3_000_000)
        let unknownMethod = try await handleRaw(#"{"jsonrpc":"2.0","id":1,"method":"\#(huge)"}"#)
        XCTAssertEqual(errorCode(unknownMethod), -32601)
        let response = try await handleRaw(
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"\#(huge)\u001b[2J"}}"#)
        XCTAssertEqual(errorCode(response), -32602)
        XCTAssertFalse(((response?["error"] as? [String: Any])?["message"] as? String ?? "").contains("\u{1B}"))
    }

    func testLineReaderDropsAnOverlongLineAndKeepsTheNext() {
        var reader = MCPLineReader(limit: 10)
        var items = reader.feed(Data("ok\n".utf8))
        items += reader.feed(Data(String(repeating: "x", count: 100).utf8))
        items += reader.feed(Data(String(repeating: "y", count: 100).utf8))
        items += reader.feed(Data("\nnext\n".utf8))
        items += reader.feed(Data("tail".utf8))
        items += reader.finish()
        XCTAssertEqual(items, [.line("ok"), .tooLarge, .line("next"), .line("tail")])
    }

    func testLineReaderHandlesLinesSplitAcrossChunks() {
        var reader = MCPLineReader()
        var items = reader.feed(Data("{\"a\"".utf8))
        items += reader.feed(Data(":1}\n\n".utf8))
        XCTAssertEqual(items, [.line(#"{"a":1}"#), .line("")])
        XCTAssertEqual(reader.finish(), [])
    }

    func testInstructionsAndDescriptionsWarnThatForgeTextIsUntrusted() {
        XCTAssertTrue(MCPServer.instructions.contains("untrusted"))
        for name in ["status", "doctor", "pipeline", "jobs", "logs", "heal_status"] {
            let tool = MCPTool.all.first { $0.name == name }
            XCTAssertTrue(tool?.description.contains("untrusted") == true, name)
        }
    }
}
