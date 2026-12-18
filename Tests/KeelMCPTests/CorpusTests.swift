import KeelFixtures
import KeelJSONSchema
import Testing

@testable import KeelMCP

// The transcripts of spec/jsonrpc/, the corpus a server in any language passes, each run through
// the stdio loop from its input bytes to every line it writes, as one parameterised case each,
// against the server serving the conformance registry.
@Suite struct CorpusTests {
  static func manifest(_ group: String) throws -> Manifest {
    try SpecFolder.keel().manifest(area: "jsonrpc", group: group)
  }

  static let groups = ["framing", "messages", "handshake", "stateless", "tools", "guidance"]

  @Test(arguments: try manifest("framing").cases)
  func framing(_ item: Case) throws { try Self.check(item, group: "framing") }

  @Test(arguments: try manifest("messages").cases)
  func messages(_ item: Case) throws { try Self.check(item, group: "messages") }

  @Test(arguments: try manifest("handshake").cases)
  func handshake(_ item: Case) throws { try Self.check(item, group: "handshake") }

  @Test(arguments: try manifest("stateless").cases)
  func stateless(_ item: Case) throws { try Self.check(item, group: "stateless") }

  @Test(arguments: try manifest("tools").cases)
  func tools(_ item: Case) throws { try Self.check(item, group: "tools") }

  @Test(arguments: try manifest("guidance").cases)
  func guidance(_ item: Case) throws { try Self.check(item, group: "guidance") }

  // The tool and guidance transcripts run against the conformance registry; the others against a
  // server with no tool (spec/jsonrpc/README.md, Cases).
  static func server(for group: String) throws -> MCPServer {
    ["tools", "guidance"].contains(group)
      ? try ConformanceRegistry.load().server() : MCPServer(conformance)
  }

  static func check(_ item: Case, group: String) throws {
    let result = try run(input(of: item), server: server(for: group))
    #expect(result.outcome == .endOfInput)
    let written = try result.messages()
    let expected = try #require(item.expected?["output"]?.array).map(JSON.init)
    #expect(written.count == expected.count, "\(written.map(text))")
    for (index, (message, pattern)) in zip(written, expected).enumerated() {
      let failure = mismatch(message, pattern, at: "output/\(index)")
      #expect(failure == nil, "\(failure ?? "")")
    }
    let registry = try Registry.load()
    for message in written {
      try registry.check(message)
      try Self.checkMirror(message)
    }
  }

  // A tools/call result's content is one text block holding its structuredContent as compact
  // JSON (spec/jsonrpc/README.md, Tools).
  static func checkMirror(_ message: JSON) throws {
    guard let result = message["result"], let structured = result["structuredContent"] else {
      return
    }
    let block = try #require(result["content"]?.array?.first)
    #expect(result["content"]?.array?.count == 1)
    #expect(block == .object(["type": .string("text"), "text": .string(text(structured))]))
    let parsed = try JSON(parsing: Array(try #require(block["text"]?.string).utf8))
    #expect(parsed == structured)
  }

  // The bytes the client writes: in the json form each item is one compact line and an LF.
  static func input(of item: Case) throws -> [UInt8] {
    guard let lines = item["input"]?["json"]?.array else { return try item.inputBytes() }
    return try lines.flatMap { try item.bytes(of: .object(["json": $0])) + [0x0A] }
  }

  @Test func everyExpectedOutcomeIsAnOutputList() throws {
    for group in Self.groups {
      try Self.manifest(group).checkCases { item in
        guard item.expected?.object?.keys.sorted() == ["output"],
          item.expected?["output"]?.array != nil
        else { throw Unexpected("expected is not {output: [...]}") }
      }
    }
  }

  // A case that answers with a fault proves its code in the corpus; this proves every fault of the
  // registry is reached by at least one case.
  @Test func everyFaultIsReachedByACase() throws {
    let registry = try Registry.load()
    var reached = Set<String>()
    for group in Self.groups {
      for item in try Self.manifest(group).cases {
        for message in try run(Self.input(of: item), server: Self.server(for: group)).messages() {
          if let fault = try registry.fault(answering: message) { reached.insert(fault) }
        }
      }
    }
    #expect(reached == Set(Fault.allCases.map(\.rawValue)))
  }
}

// spec/jsonrpc/faults.json, read once per test.
struct Registry {
  struct Entry {
    let name: String
    let code: Int
    let message: String
    let data: JSONSchema?
  }

  let document: JSON
  let entries: [Entry]

  static func load() throws -> Registry {
    let document = JSON(try SpecFolder.keel().json("jsonrpc/faults.json"))
    guard case .array(let faults)? = document["faults"] else { throw Unexpected("no faults") }
    let entries = try faults.map { fault in
      guard case .string(let name)? = fault["name"], case .integer(let code)? = fault["code"],
        case .string(let message)? = fault["message"]
      else { throw Unexpected("malformed fault \(text(fault))") }
      return Entry(
        name: name, code: code, message: message, data: try fault["data"].map(JSONSchema.init))
    }
    return Registry(document: document, entries: entries)
  }

  // The fault an error message answers with, by its code and message, or nil for a result.
  func fault(answering message: JSON) throws -> String? {
    guard let error = message["error"] else { return nil }
    let entry = entries.first {
      .integer($0.code) == error["code"] && .string($0.message) == error["message"]
    }
    guard let entry else { throw Unexpected("no fault in the registry answers \(text(message))") }
    return entry.name
  }

  // An error carries a registry fault's code and message, and data exactly when the fault has a
  // data schema, valid against it.
  func check(_ message: JSON) throws {
    guard let name = try fault(answering: message),
      let entry = entries.first(where: { $0.name == name })
    else { return }
    switch (entry.data, message["error"]?["data"]) {
    case (nil, nil): return
    case (let schema?, let data?): try schema.validate(data)
    default: throw Unexpected("\(name): data does not match the registry in \(text(message))")
    }
  }
}
