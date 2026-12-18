import KeelJSONSchema
import Synchronization
import Testing

@testable import KeelMCP

// What the tool transcripts leave to the registry: the tools and registries refused when they are
// made, a server without tools or pages, what a handler receives and the answers it may give.
@Suite struct ToolTests {
  static let object: JSON = .object(["type": .string("object")])
  static let hints = MCPToolAnnotations(
    readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)

  static func tool(
    _ name: String, input: JSON = object, output: JSON = object,
    handler: @escaping @Sendable (MCPToolCall) -> MCPToolResult = { _ in answer([:]) }
  ) throws(MCPToolError) -> MCPTool {
    try MCPTool(
      name: name, title: "Title", description: "Description.", inputSchema: input,
      outputSchema: output, annotations: hints, handler: handler)
  }

  static func answer(_ object: [String: JSON], isError: Bool = false) -> MCPToolResult {
    try! MCPToolResult(structuredContent: object, isError: isError)
  }

  static func request(_ id: Int, _ method: String, _ params: JSON = .object([:])) -> String {
    text(
      .object([
        "jsonrpc": .string("2.0"), "id": .integer(id), "method": .string(method), "params": params,
      ]))
  }

  static let initialize = request(0, "initialize")

  static func answers(_ server: MCPServer, _ requests: [String]) -> [JSON] {
    var server = server
    return requests.compactMap { server.handle(line: line($0)) }
  }

  @Test func aNameOutsideTheAllowedCharactersAndLengthIsRefused() throws {
    for name in ["", String(repeating: "a", count: 129), "a b", "caf\u{E9}", "a/b", "a:b"] {
      #expect(throws: MCPToolError.nameInvalid(name)) { try Self.tool(name) }
    }
    for name in [String(repeating: "a", count: 128), "A-z_0.9", "x"] {
      let made = try Self.tool(name)
      #expect(made.name == name)
    }
  }

  @Test func aSchemaThatIsNotAnObjectSchemaIsRefused() {
    let refused: [JSON] = [
      .bool(true), .object([:]), .object(["type": .string("string")]),
      .object(["type": .array([.string("object")])]),
      .object(["type": .string("object"), "minProperties": .number(.nan)]),
    ]
    for schema in refused {
      #expect(throws: MCPToolError.inputSchemaInvalid(tool: "t", reason: nil)) {
        try Self.tool("t", input: schema)
      }
      #expect(throws: MCPToolError.outputSchemaInvalid(tool: "t", reason: nil)) {
        try Self.tool("t", output: schema)
      }
    }
  }

  @Test func aSchemaTheValidatorRefusesIsRefusedWithItsReason() {
    let schema: JSON = .object(["type": .string("object"), "format": .string("date")])
    #expect(
      throws: MCPToolError.inputSchemaInvalid(
        tool: "t", reason: .unsupportedKeyword(at: "/format"))
    ) { try Self.tool("t", input: schema) }
    #expect(
      throws: MCPToolError.outputSchemaInvalid(
        tool: "t", reason: .unsupportedKeyword(at: "/format"))
    ) { try Self.tool("t", output: schema) }
  }

  @Test func aRegistryWithARepeatedNameOrAPageSizeBelowOneIsRefused() throws {
    let tools = [try Self.tool("a"), try Self.tool("b"), try Self.tool("a")]
    #expect(throws: MCPToolError.nameRepeated("a")) {
      try MCPServer(conformance, tools: tools, pageSize: nil)
    }
    #expect(throws: MCPToolError.pageSizeInvalid(0)) {
      try MCPServer(conformance, tools: [try Self.tool("a")], pageSize: 0)
    }
  }

  @Test func aServerWithoutToolsServesNeitherToolMethod() throws {
    for server in [MCPServer(conformance), try MCPServer(conformance, tools: [], pageSize: 1)] {
      let found = Self.answers(
        server,
        [
          Self.initialize, Self.request(1, "tools/list"),
          Self.request(2, "tools/call", .object(["name": .string("a")])),
        ])
      #expect(found[0]["result"]?["capabilities"] == .object([:]))
      #expect(found[1]["error"]?["code"] == .integer(-32601))
      #expect(found[2]["error"]?["code"] == .integer(-32601))
      let meta: JSON = .object([
        "io.modelcontextprotocol/protocolVersion": .string("2026-07-28"),
        "io.modelcontextprotocol/clientCapabilities": .object([:]),
      ])
      let stateless = Self.answers(
        server,
        [
          Self.request(1, "server/discover", .object(["_meta": meta])),
          Self.request(2, "tools/list", .object(["_meta": meta])),
          Self.request(3, "tools/call", .object(["name": .string("a"), "_meta": meta])),
        ])
      #expect(stateless[0]["result"]?["capabilities"] == .object([:]))
      #expect(stateless[1]["error"]?["code"] == .integer(-32601))
      #expect(stateless[2]["error"]?["code"] == .integer(-32601))
    }
  }

  @Test func aServerWithToolsAnswersEveryOtherMethodAsWithout() throws {
    let server = try MCPServer(conformance, tools: [try Self.tool("a")], pageSize: nil)
    let found = Self.answers(
      server, [Self.initialize, Self.request(1, "ping"), Self.request(2, "unknown/method")])
    #expect(found[1]["result"] == .object([:]))
    #expect(found[2]["error"]?["code"] == .integer(-32601))
    let meta: JSON = .object([
      "io.modelcontextprotocol/protocolVersion": .string("2026-07-28"),
      "io.modelcontextprotocol/clientCapabilities": .object([:]),
    ])
    let stateless = Self.answers(
      server,
      [
        Self.request(1, "server/discover", .object(["_meta": meta])),
        Self.request(2, "unknown/method", .object(["_meta": meta])),
        Self.request(3, "ping", .object(["_meta": meta])),
      ])
    #expect(stateless[0]["result"]?["supportedVersions"] != nil)
    #expect(stateless[1]["error"]?["code"] == .integer(-32601))
    #expect(stateless[2]["error"]?["code"] == .integer(-32601))
  }

  @Test func withoutAPageSizeEveryToolIsOnOnePageAndNoCursorIsValid() throws {
    let tools = try ["a", "b", "c"].map { try Self.tool($0) }
    let server = try MCPServer(conformance, tools: tools, pageSize: nil)
    let found = Self.answers(
      server,
      [
        Self.initialize, Self.request(1, "tools/list"),
        Self.request(2, "tools/list", .object(["cursor": .string("1")])),
      ])
    let listed = try #require(found[1]["result"])
    #expect(listed["tools"]?.array?.compactMap { $0["name"]?.string } == ["a", "b", "c"])
    #expect(listed["nextCursor"] == nil)
    #expect(found[2]["error"]?["data"] == .object(["member": .string("cursor")]))
  }

  @Test func pagesFollowThePageSizeUpToTheLastTool() throws {
    let tools = try (0..<5).map { try Self.tool("t\($0)") }
    for (size, cursors) in [(1, ["1", "2", "3", "4"]), (2, ["2", "4"]), (5, []), (9, [])] {
      let server = try MCPServer(conformance, tools: tools, pageSize: size)
      var requests = [Self.initialize, Self.request(1, "tools/list")]
      for (index, cursor) in cursors.enumerated() {
        requests.append(Self.request(index + 2, "tools/list", .object(["cursor": .string(cursor)])))
      }
      let pages = Self.answers(server, requests).dropFirst().compactMap { $0["result"] }
      #expect(pages.compactMap { $0["nextCursor"]?.string } == cursors)
      let names = pages.flatMap { $0["tools"]?.array ?? [] }.compactMap { $0["name"]?.string }
      #expect(names == tools.map(\.name))
    }
  }

  @Test func aCursorPastWhatAnIntHoldsIsRefused() throws {
    let server = try MCPServer(conformance, tools: [try Self.tool("a")], pageSize: 1)
    let cursor = String(repeating: "9", count: 40)
    let found = Self.answers(
      server,
      [Self.initialize, Self.request(1, "tools/list", .object(["cursor": .string(cursor)]))])
    #expect(found[1]["error"]?["data"] == .object(["member": .string("cursor")]))
  }

  @Test func theStatelessListCarriesTheConfiguredCacheHints() throws {
    let server = try MCPServer(conformance, tools: [try Self.tool("a")], pageSize: nil)
    let meta: JSON = .object([
      "_meta": .object([
        "io.modelcontextprotocol/protocolVersion": .string("2026-07-28"),
        "io.modelcontextprotocol/clientCapabilities": .object([:]),
      ])
    ])
    let result = try #require(
      Self.answers(server, [Self.request(1, "tools/list", meta)])[0]["result"])
    #expect(result["ttlMs"] == .integer(300_000))
    #expect(result["cacheScope"] == .string("private"))
  }

  @Test func theHandlerGetsTheNameAndTheArgumentsAsSentAndRunsOnlyForValidOnes() throws {
    final class Calls: Sendable {
      let list = Mutex<[MCPToolCall]>([])
    }
    let calls = Calls()
    let input: JSON = .object([
      "type": .string("object"),
      "properties": .object(["n": .object(["type": .string("integer")])]),
    ])
    let tool = try Self.tool("count", input: input) { call in
      calls.list.withLock { $0.append(call) }
      return Self.answer(["seen": .integer(call.arguments.count)])
    }
    let server = try MCPServer(conformance, tools: [tool], pageSize: nil)
    let found = Self.answers(
      server,
      [
        Self.initialize, Self.request(1, "tools/call", .object(["name": .string("count")])),
        Self.request(
          2, "tools/call",
          .object(["name": .string("count"), "arguments": .object(["n": .string("x")])])),
        Self.request(
          3, "tools/call",
          .object(["name": .string("count"), "arguments": .object(["n": .integer(2), "m": .null])])),
      ])
    #expect(found[2]["error"]?["data"] == .object(["pointer": .string("/n")]))
    #expect(
      calls.list.withLock { $0 }
        == [
          MCPToolCall(name: "count", arguments: [:]),
          MCPToolCall(name: "count", arguments: ["n": .integer(2), "m": .null]),
        ])
    #expect(found[3]["result"]?["structuredContent"] == .object(["seen": .integer(2)]))
  }

  @Test func anAnswerFailingTheOutputSchemaIsRefusedEvenAnError() throws {
    let output: JSON = .object([
      "type": .string("object"), "required": .array([.string("n")]),
      "properties": .object(["n": .object(["type": .string("integer")])]),
    ])
    let tool = try Self.tool("t", output: output) { call in
      Self.answer(call.arguments, isError: call.arguments["fail"] != nil)
    }
    let server = try MCPServer(conformance, tools: [tool], pageSize: nil)
    let call = { (id: Int, arguments: [String: JSON]) in
      Self.request(
        id, "tools/call", .object(["name": .string("t"), "arguments": .object(arguments)]))
    }
    let found = Self.answers(
      server,
      [
        Self.initialize, call(1, ["n": .string("x")]), call(2, [:]), call(3, ["n": .integer(1)]),
        call(4, ["fail": .bool(true), "n": .integer(2)]), call(5, ["fail": .bool(true)]),
      ])
    #expect(found[1]["error"]?["code"] == .integer(-32603))
    #expect(found[1]["error"]?["data"] == .object(["pointer": .string("/n")]))
    #expect(found[2]["error"]?["data"] == .object(["pointer": .string("")]))
    #expect(found[3]["result"]?["structuredContent"] == .object(["n": .integer(1)]))
    #expect(found[4]["result"]?["isError"] == .bool(true))
    #expect(found[5]["error"]?["data"] == .object(["pointer": .string("")]))
  }

  @Test func aNameIsMatchedByteForByteNotByCanonicalEquivalence() throws {
    let server = try MCPServer(conformance, tools: [try Self.tool("K")], pageSize: nil)
    let found = Self.answers(
      server,
      [
        Self.initialize, Self.request(1, "tools/call", .object(["name": .string("\u{212A}")])),
        Self.request(2, "tools/call", .object(["name": .string("K")])),
      ])
    #expect(found[1]["error"]?["data"] == .object(["name": .string("\u{212A}")]))
    #expect(found[2]["result"]?["isError"] == .bool(false))
  }

  @Test func theMirrorIsTheAnswerAsCompactJSON() throws {
    let tool = try Self.tool("t") { _ in
      Self.answer(
        ["b": .array([.integer(1), .number(0.5)]), "a": .string("\u{E9}/\n\"")], isError: true)
    }
    let server = try MCPServer(conformance, tools: [tool], pageSize: nil)
    let found = Self.answers(
      server, [Self.initialize, Self.request(1, "tools/call", .object(["name": .string("t")]))])
    let result = try #require(found[1]["result"])
    #expect(
      result["content"]
        == .array([
          .object([
            "type": .string("text"), "text": .string(#"{"a":"\#u{E9}/\n\"","b":[1,0.5]}"#),
          ])
        ]))
    #expect(result["isError"] == .bool(true))
  }

  @Test func anAnswerHoldingANumberThatIsNotFiniteIsRefusedWhereItIs() {
    #expect(throws: MCPToolError.answerNotFinite(at: "/a~1b~0/1")) {
      try MCPToolResult(
        structuredContent: [
          "a/b~": .array([.integer(1), .number(.infinity)]), "z": .number(.nan),
        ],
        isError: false)
    }
    #expect(throws: MCPToolError.answerNotFinite(at: "/b")) {
      try MCPToolResult(
        structuredContent: ["c": .number(.nan), "b": .number(-.infinity)], isError: true)
    }
  }
}
