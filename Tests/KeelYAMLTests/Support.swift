import Foundation
import KeelFixtures

@testable import KeelYAML

/// JSON read without losing what Foundation's decoders lose: two member names that differ only in
/// Unicode normalization stay two members, as the corpus's expected values need.
indirect enum ExactJSON {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([ExactJSON])
  case object([(String, ExactJSON)])

  /// The member `key`, its name compared scalar by scalar.
  subscript(key: String) -> ExactJSON? {
    guard case .object(let members) = self else { return nil }
    return members.first { same($0.0, key) }?.1
  }

  init(parsing bytes: [UInt8]) throws {
    var reader = Reader(bytes: bytes)
    self = try reader.value()
    reader.skipSpace()
    guard reader.at == bytes.count else { throw Unexpected("trailing bytes at \(reader.at)") }
  }

  struct Reader {
    let bytes: [UInt8]
    var at = 0

    mutating func skipSpace() {
      while at < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[at]) { at += 1 }
    }

    mutating func take(_ literal: String) -> Bool {
      guard bytes[at...].starts(with: literal.utf8) else { return false }
      at += literal.utf8.count
      return true
    }

    mutating func value() throws -> ExactJSON {
      skipSpace()
      guard at < bytes.count else { throw Unexpected("JSON ends early") }
      switch bytes[at] {
      case UInt8(ascii: "{"):
        at += 1
        var members: [(String, ExactJSON)] = []
        skipSpace()
        if take("}") { return .object(members) }
        repeat {
          skipSpace()
          let name = try string()
          skipSpace()
          guard take(":") else { throw Unexpected("no colon at \(at)") }
          members.append((name, try value()))
          skipSpace()
        } while take(",")
        guard take("}") else { throw Unexpected("unclosed object at \(at)") }
        return .object(members)
      case UInt8(ascii: "["):
        at += 1
        var items: [ExactJSON] = []
        skipSpace()
        if take("]") { return .array(items) }
        repeat {
          items.append(try value())
          skipSpace()
        } while take(",")
        guard take("]") else { throw Unexpected("unclosed array at \(at)") }
        return .array(items)
      case UInt8(ascii: "\""): return .string(try string())
      default:
        if take("null") { return .null }
        if take("true") { return .bool(true) }
        if take("false") { return .bool(false) }
        let start = at
        while at < bytes.count, "+-.eE0123456789".utf8.contains(bytes[at]) { at += 1 }
        guard let number = Double(String(decoding: bytes[start..<at], as: UTF8.self)) else {
          throw Unexpected("no JSON value at \(start)")
        }
        return .number(number)
      }
    }

    mutating func string() throws -> String {
      guard take("\"") else { throw Unexpected("no string at \(at)") }
      var scalars = String.UnicodeScalarView()
      var raw: [UInt8] = []
      func flush() {
        scalars.append(contentsOf: String(decoding: raw, as: UTF8.self).unicodeScalars)
        raw.removeAll()
      }
      while at < bytes.count, bytes[at] != UInt8(ascii: "\"") {
        guard bytes[at] == UInt8(ascii: "\\") else {
          raw.append(bytes[at])
          at += 1
          continue
        }
        flush()
        guard at + 1 < bytes.count else { throw Unexpected("escape at the end") }
        let code = bytes[at + 1]
        at += 2
        let simple: [UInt8: Unicode.Scalar] = [
          UInt8(ascii: "\""): "\"", UInt8(ascii: "\\"): "\\", UInt8(ascii: "/"): "/",
          UInt8(ascii: "b"): "\u{08}", UInt8(ascii: "f"): "\u{0C}", UInt8(ascii: "n"): "\n",
          UInt8(ascii: "r"): "\r", UInt8(ascii: "t"): "\t",
        ]
        if let scalar = simple[code] {
          scalars.append(scalar)
          continue
        }
        guard code == UInt8(ascii: "u") else { throw Unexpected("bad escape at \(at)") }
        var unit = try hex()
        if (0xD800...0xDBFF).contains(unit), take("\\u") {
          unit = 0x10000 + ((unit - 0xD800) << 10) + (try hex() - 0xDC00)
        }
        guard let scalar = Unicode.Scalar(unit) else { throw Unexpected("bad scalar at \(at)") }
        scalars.append(scalar)
      }
      flush()
      guard take("\"") else { throw Unexpected("unclosed string") }
      return String(scalars)
    }

    mutating func hex() throws -> UInt32 {
      guard at + 4 <= bytes.count,
        let unit = UInt32(String(decoding: bytes[at..<(at + 4)], as: UTF8.self), radix: 16)
      else { throw Unexpected("bad \\u escape at \(at)") }
      at += 4
      return unit
    }
  }
}

/// Whether two strings hold the same Unicode scalars, which Swift's `==` doesn't ask.
func same(_ left: String, _ right: String) -> Bool {
  left.unicodeScalars.elementsEqual(right.unicodeScalars)
}

/// Whether a read node equals an expected value as JSON, numbers compared by value and member
/// names scalar by scalar.
func matches(_ node: YAMLNode, _ expected: ExactJSON) -> Bool {
  switch (node.value, expected) {
  case (.null, .null): return true
  case (.bool(let value), .bool(let other)): return value == other
  case (.integer(let value), .number(let other)): return Double(value) == other
  case (.number(let value), .number(let other)): return value == other
  case (.string(let value), .string(let other)): return same(value, other)
  case (.sequence(let items), .array(let others)):
    return items.count == others.count && zip(items, others).allSatisfy(matches)
  case (.mapping(let entries), .object(let members)):
    return entries.count == members.count
      && members.allSatisfy { name, value in
        entries.first { same($0.key, name) }.map { matches($0.value, value) } ?? false
      }
  default: return false
  }
}

/// The node at an RFC 6901 pointer, with the key span of the entry it is the value of.
func node(_ root: YAMLNode, at pointer: String) -> (node: YAMLNode, keySpan: Range<Int>?)? {
  var current = root
  var keySpan: Range<Int>?
  guard !pointer.isEmpty else { return (root, nil) }
  for token in pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst() {
    let name = token.replacingOccurrences(of: "~1", with: "/")
      .replacingOccurrences(of: "~0", with: "~")
    switch current.value {
    case .sequence(let items):
      guard let index = Int(name), items.indices.contains(index) else { return nil }
      current = items[index]
      keySpan = nil
    case .mapping(let entries):
      guard let entry = entries.first(where: { same($0.key, name) }) else { return nil }
      current = entry.value
      keySpan = entry.keySpan
    default: return nil
    }
  }
  return (current, keySpan)
}

/// The corpus's name for a node's kind.
func kind(_ node: YAMLNode) -> String {
  switch node.value {
  case .null: "null"
  case .bool: "boolean"
  case .integer: "integer"
  case .number: "number"
  case .string: "string"
  case .sequence: "sequence"
  case .mapping: "mapping"
  }
}

/// A span as the corpus writes it.
func span(_ value: JSONValue?) -> Range<Int>? {
  guard let start = value?["start"]?.integer, let end = value?["end"]?.integer, start <= end else {
    return nil
  }
  return start..<end
}

/// What reading `bytes` gives: a node or the error.
func read(_ bytes: [UInt8], _ reader: YAMLReader, in bounds: Range<Int>? = nil) -> Result<
  YAMLNode, YAMLError
> {
  do {
    return .success(try reader.read(bytes, in: bounds))
  } catch {
    return .failure(error)
  }
}

/// The profiles of spec/yaml/profiles/, by name.
enum Profiles {
  static func folder() throws -> SpecFolder { try SpecFolder.keel() }

  /// Every profile file, with its rules as the file writes them.
  static func all() throws -> [(name: String, profile: YAMLProfile, rules: [String: String])] {
    let url = try folder().path("yaml/profiles")
    let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
      .filter { $0.hasSuffix(".json") }.sorted()
    guard !names.isEmpty else { throw Unexpected("no profiles in \(url.path)") }
    return try names.map { file in
      let document = try folder().json("yaml/profiles/\(file)")
      guard let rules = document["rules"]?.object, let name = document["name"]?.string else {
        throw Unexpected("\(file) has no name or rules")
      }
      let options = try rules.mapValues { value in
        guard let option = value.string else { throw Unexpected("\(file): \(value)") }
        return option
      }
      return (name, try profile(options), options)
    }
  }

  static func named(_ name: String) throws -> YAMLProfile {
    guard let found = try all().first(where: { $0.name == name }) else {
      throw Unexpected("no profile \(name)")
    }
    return found.profile
  }

  /// A profile from a file's rules; every switch must be set to one of its options.
  static func profile(_ rules: [String: String]) throws -> YAMLProfile {
    func option<T: RawRepresentable>(_ name: String) throws -> T where T.RawValue == String {
      guard let value = rules[name].flatMap(T.init(rawValue:)) else {
        throw Unexpected("switch \(name) is \(rules[name] ?? "missing")")
      }
      return value
    }
    return YAMLProfile(
      byteOrderMark: try option("byte-order-mark"), null: try option("null"),
      exponents: try option("exponents"), plainDates: try option("plain-dates"),
      flowPlainColon: try option("flow-plain-colon"), multiLineFlow: try option("multi-line-flow"),
      multiLineScalars: try option("multi-line-scalars"),
      foldedScalars: try option("folded-scalars"), keepChomping: try option("keep-chomping"),
      errorKinds: try option("error-kinds"))
  }
}

/// A test's own failure, with what it found.
struct Unexpected: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}
