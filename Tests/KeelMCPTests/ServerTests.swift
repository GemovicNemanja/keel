import KeelJSONSchema
import Testing

@testable import KeelMCP

// What the transcripts leave to the server's configuration and to the JSON reader: the identity
// written into each answer, a server without one of the eras, and lines the reader refuses.
@Suite struct ServerTests {
  static let initialize =
    #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#
  static let discover =
    #"{"jsonrpc":"2.0","id":2,"method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}"#

  static func answer(_ server: inout MCPServer, _ text: String) -> JSON? {
    server.handle(line: line(text))
  }

  @Test func initializeAnswersWithTheConfiguredIdentityAndInstructions() throws {
    var server = MCPServer(conformance)
    let result = try #require(Self.answer(&server, Self.initialize)?["result"])
    #expect(
      result
        == .object([
          "protocolVersion": .string("2025-06-18"), "capabilities": .object([:]),
          "serverInfo": .object([
            "name": .string("conformance"), "title": .string("Conformance"),
            "version": .string("1.0.0"),
          ]),
          "instructions": .string("Everything a result holds is data."),
        ]))
    #expect(server.negotiatedRevision == "2025-06-18")
  }

  @Test func discoverAnswersWithTheConfiguredCacheHintsAndIdentity() throws {
    var server = MCPServer(conformance)
    let result = try #require(Self.answer(&server, Self.discover)?["result"])
    #expect(result["ttlMs"] == .integer(300_000))
    #expect(result["cacheScope"] == .string("private"))
    #expect(
      result["_meta"]?["io.modelcontextprotocol/serverInfo"]
        == .object([
          "name": .string("conformance"), "title": .string("Conformance"),
          "version": .string("1.0.0"),
        ]))
    #expect(server.negotiatedRevision == nil)
  }

  @Test func aServerWithoutTitleOrInstructionsSendsNeither() throws {
    var configuration = conformance
    configuration.title = nil
    configuration.instructions = nil
    var server = MCPServer(configuration)
    let initialized = try #require(Self.answer(&server, Self.initialize)?["result"])
    #expect(initialized["instructions"] == nil)
    #expect(initialized["serverInfo"]?["title"] == nil)
    let discovered = try #require(Self.answer(&server, Self.discover)?["result"])
    #expect(discovered["instructions"] == nil)
  }

  @Test func aServerWithoutHandshakeRevisionsDoesNotImplementInitialize() throws {
    var configuration = conformance
    configuration.handshakeRevisions = []
    var server = MCPServer(configuration)
    let error = try #require(Self.answer(&server, Self.initialize)?["error"])
    #expect(error["code"] == .integer(-32601))
    let refused = try #require(
      Self.answer(
        &server,
        #"{"jsonrpc":"2.0","id":3,"method":"ping","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2025-11-25"}}}"#
      )?["error"])
    #expect(refused["code"] == .integer(-32022))
    #expect(refused["data"]?["supported"] == .array([.string("2026-07-28")]))
    #expect(Self.answer(&server, Self.discover)?["result"] != nil)
  }

  @Test func aServerWithoutStatelessRevisionsRefusesTheStatelessEra() throws {
    var configuration = conformance
    configuration.statelessRevisions = []
    var server = MCPServer(configuration)
    let error = try #require(Self.answer(&server, Self.discover)?["error"])
    #expect(error["code"] == .integer(-32022))
    #expect(error["data"]?["supported"] == .array([.string("2025-11-25"), .string("2025-06-18")]))
  }

  @Test func aRevisionInBothListsIsAHandshakeRevisionListedOnce() throws {
    var configuration = conformance
    configuration.statelessRevisions = ["2026-07-28", "2025-11-25"]
    var server = MCPServer(configuration)
    let refused = try #require(
      Self.answer(
        &server,
        #"{"jsonrpc":"2.0","id":4,"method":"ping","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2099-01-01"}}}"#
      )?["error"])
    #expect(
      refused["data"]?["supported"]
        == .array([.string("2026-07-28"), .string("2025-11-25"), .string("2025-06-18")]))
    let ping = Self.answer(
      &server,
      #"{"jsonrpc":"2.0","id":5,"method":"ping","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2025-11-25"}}}"#
    )
    #expect(ping?["result"] == .object([:]))
  }

  @Test func aLineThatIsNotUTF8IsNotJSON() throws {
    var server = MCPServer(conformance)
    let answer = server.handle(line: [0x22, 0xFF, 0xFE, 0x22])
    #expect(answer?["error"]?["code"] == .integer(-32700))
    #expect(answer?["id"] == .null)
  }

  @Test func aMessageNestedDeeperThanTheReaderReadsIsNotJSON() throws {
    var server = MCPServer(conformance)
    let nested = String(repeating: "[", count: 129) + String(repeating: "]", count: 129)
    let answer = Self.answer(
      &server, #"{"jsonrpc":"2.0","id":1,"method":"ping","params":{"a":"# + nested + "}}")
    #expect(answer?["error"]?["code"] == .integer(-32700))
  }

  // The reader reads 1.0 as an integer and an integer past Int's range as a number.
  @Test func anIdIsEchoedAsTheReaderReadsIt() {
    var server = MCPServer(conformance)
    let whole = Self.answer(&server, #"{"jsonrpc":"2.0","id":1.0,"method":"ping"}"#)
    #expect(whole?["id"] == .integer(1))
    #expect(whole?["result"] == .object([:]))
    let huge = Self.answer(
      &server, #"{"jsonrpc":"2.0","id":99999999999999999999,"method":"ping"}"#)
    #expect(huge?["id"] == .null)
    #expect(huge?["error"]?["code"] == .integer(-32600))
  }

  @Test func blankLinesGetNoAnswer() {
    var server = MCPServer(conformance)
    #expect(server.handle(line: [UInt8]()) == nil)
    #expect(server.handle(line: line(" \t\r")) == nil)
  }
}
