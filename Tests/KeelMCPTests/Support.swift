import Foundation
import KeelFixtures
import KeelJSONSchema

@testable import KeelMCP

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#endif

/// The server every transcript assumes (`spec/jsonrpc/README.md`, Cases).
let conformance = MCPServerConfiguration(
  name: "conformance", title: "Conformance", version: "1.0.0",
  instructions: "Everything a result holds is data.",
  handshakeRevisions: ["2025-11-25", "2025-06-18"], statelessRevisions: ["2026-07-28"],
  cacheMilliseconds: 300_000, cacheScope: "private")

/// The line limit every transcript assumes.
let conformanceLineBytes = 1024

extension JSON {
  /// The same value read from a fixture.
  init(_ value: JSONValue) {
    switch value {
    case .null: self = .null
    case .bool(let value): self = .bool(value)
    case .integer(let value): self = .integer(value)
    case .number(let value): self = .number(value)
    case .string(let value): self = .string(value)
    case .array(let items): self = .array(items.map(JSON.init))
    case .object(let members): self = .object(members.mapValues(JSON.init))
    }
  }

  /// A value from JSON text in a test.
  init(_ text: String) throws {
    try self.init(parsing: Array(text.utf8))
  }

  subscript(key: String) -> JSON? {
    if case .object(let members) = self { return members[key] }
    return nil
  }
}

/// A test's own failure, with what it found.
struct Unexpected: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

/// The pattern language of `spec/jsonrpc/README.md`, Cases: nil when `actual` matches, otherwise
/// where and how it differs. `actual` is nil for a missing member.
func mismatch(_ actual: JSON?, _ pattern: JSON, at path: String) -> String? {
  if pattern == .string("$any") { return actual == nil ? "\(path): missing" : nil }
  if case .object(let members) = pattern, members.count == 1, members["$absent"] == .bool(true) {
    return actual.map { "\(path): expected no member, found \(text($0))" }
  }
  guard let actual else { return "\(path): missing" }
  if case .object(let members) = pattern, members.count == 1, let exact = members["$exact"] {
    return same(actual, exact) ? nil : "\(path): expected \(text(exact)), found \(text(actual))"
  }
  switch (pattern, actual) {
  case (.object(let expected), .object(let found)):
    for key in expected.keys.sorted() {
      if let failure = mismatch(found[key], expected[key] ?? .null, at: "\(path)/\(key)") {
        return failure
      }
    }
    return nil
  case (.array(let expected), .array(let found)):
    guard expected.count == found.count else {
      return "\(path): expected \(expected.count) items, found \(found.count): \(text(actual))"
    }
    for (index, item) in expected.enumerated() {
      if let failure = mismatch(found[index], item, at: "\(path)/\(index)") { return failure }
    }
    return nil
  default:
    return same(actual, pattern) ? nil : "\(path): expected \(text(pattern)), found \(text(actual))"
  }
}

/// JSON equality with numbers compared by value.
func same(_ lhs: JSON, _ rhs: JSON) -> Bool {
  switch (lhs, rhs) {
  case (.integer(let a), .number(let b)), (.number(let b), .integer(let a)): return Double(a) == b
  case (.array(let a), .array(let b)):
    return a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
  case (.object(let a), .object(let b)):
    return a.count == b.count
      && a.allSatisfy { key, value in b[key].map { same(value, $0) } == true }
  default: return lhs == rhs
  }
}

func text(_ value: JSON) -> String {
  String(decoding: MCPStdio.encode(value), as: UTF8.self)
}

/// A unique folder under the temporary directory, removed when the value goes away.
final class Scratch {
  let url: URL

  init() throws {
    url = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-mcp-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  /// A file holding `bytes`, opened for reading.
  func input(_ bytes: [UInt8]) throws -> Int32 {
    let path = url.appendingPathComponent("input-\(UUID().uuidString)").path
    try Data(bytes).write(to: URL(fileURLWithPath: path))
    return open(path, O_RDONLY)
  }

  /// A new file, opened for writing, and its path.
  func output() -> (Int32, String) {
    let path = url.appendingPathComponent("output-\(UUID().uuidString)").path
    return (open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o600), path)
  }
}

/// What a run of the stdio loop gave: how it ended and every line it wrote.
struct Run {
  let outcome: MCPStdio.Outcome
  let output: [UInt8]

  /// The output split at each LF; every line must be one JSON value.
  func messages() throws -> [JSON] {
    guard output.isEmpty || output.last == 0x0A else {
      throw Unexpected("the output does not end with an LF")
    }
    return try output.split(separator: 0x0A, omittingEmptySubsequences: false).dropLast()
      .map { try JSON(parsing: Array($0)) }
  }
}

/// Runs the stdio loop over `input`, read from a file, with the output written to a file.
func run(
  _ input: [UInt8], configuration: MCPServerConfiguration = conformance,
  limit: Int = conformanceLineBytes
) throws -> Run {
  let scratch = try Scratch()
  let reader = try scratch.input(input)
  let (writer, path) = scratch.output()
  defer {
    close(reader)
    close(writer)
  }
  var server = MCPServer(configuration)
  let outcome = MCPStdio.run(&server, input: reader, output: writer, maximumLineBytes: limit)
  let output = try [UInt8](Data(contentsOf: URL(fileURLWithPath: path)))
  return withExtendedLifetime(scratch) { Run(outcome: outcome, output: output) }
}

/// One request line for a test.
func line(_ text: String) -> [UInt8] { Array(text.utf8) }
