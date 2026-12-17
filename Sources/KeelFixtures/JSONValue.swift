import Foundation

/// A JSON value read from a spec document: a manifest, a case or a contract file.
///
/// A number with no fractional part that fits in `Int` reads as `.integer`; every other number
/// reads as `.number`. An object's member order is not kept, since JSON gives it no meaning.
public enum JSONValue: Sendable, Hashable {
  /// `null`.
  case null
  /// `true` or `false`.
  case bool(Bool)
  /// A number with no fractional part that fits in `Int`.
  case integer(Int)
  /// Any other number.
  case number(Double)
  /// A string.
  case string(String)
  /// An array.
  case array([JSONValue])
  /// An object.
  case object([String: JSONValue])

  /// Parses UTF-8 JSON text. Throws `FixtureError.json` when the bytes are not one JSON value.
  public init(parsing bytes: [UInt8], path: String) throws(FixtureError) {
    do {
      self = try JSONDecoder().decode(JSONValue.self, from: Data(bytes))
    } catch {
      throw .json(path: path, reason: String(describing: error))
    }
  }

  /// The member `key` of an object, or nil for a missing member or a value that is not an object.
  public subscript(key: String) -> JSONValue? {
    if case .object(let members) = self { return members[key] }
    return nil
  }

  /// The string, or nil for any other kind of value.
  public var string: String? {
    if case .string(let value) = self { return value }
    return nil
  }

  /// The integer, or nil for any other kind of value.
  public var integer: Int? {
    if case .integer(let value) = self { return value }
    return nil
  }

  /// The Boolean, or nil for any other kind of value.
  public var bool: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }

  /// The elements of an array, or nil for any other kind of value.
  public var array: [JSONValue]? {
    if case .array(let value) = self { return value }
    return nil
  }

  /// The members of an object, or nil for any other kind of value.
  public var object: [String: JSONValue]? {
    if case .object(let value) = self { return value }
    return nil
  }

  /// The value at an RFC 6901 JSON pointer. Throws `FixtureError.pointer` when the pointer is
  /// malformed or names nothing.
  public func value(at pointer: String) throws(FixtureError) -> JSONValue {
    var current = self
    for token in try Self.tokens(of: pointer) {
      guard let next = current.child(token) else { throw .pointer(pointer) }
      current = next
    }
    return current
  }

  /// Replaces the value at an RFC 6901 JSON pointer, which must name an existing location.
  /// Throws `FixtureError.pointer` when it is malformed or names nothing.
  public mutating func set(_ value: JSONValue, at pointer: String) throws(FixtureError) {
    let tokens = try Self.tokens(of: pointer)
    guard replace(tokens[...], with: value) else { throw .pointer(pointer) }
  }

  // The text of a `json` input: compact, members sorted by the UTF-8 bytes of their names, strings
  // escaped only where JSON requires it, so the same value always gives the same bytes.
  var compactText: String {
    switch self {
    case .null: return "null"
    case .bool(let value): return value ? "true" : "false"
    case .integer(let value): return String(value)
    case .number(let value): return String(describing: value)
    case .string(let value): return Self.quoted(value)
    case .array(let elements): return "[" + elements.map(\.compactText).joined(separator: ",") + "]"
    case .object(let members):
      let names = members.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
      let pairs = names.map { Self.quoted($0) + ":" + (members[$0]?.compactText ?? "null") }
      return "{" + pairs.joined(separator: ",") + "}"
    }
  }

  private func child(_ token: String) -> JSONValue? {
    switch self {
    case .object(let members): return members[token]
    case .array(let elements):
      guard let index = Self.index(token), index < elements.count else { return nil }
      return elements[index]
    default: return nil
    }
  }

  private mutating func replace(_ tokens: ArraySlice<String>, with value: JSONValue) -> Bool {
    guard let token = tokens.first else {
      self = value
      return true
    }
    switch self {
    case .object(var members):
      guard var member = members[token], member.replace(tokens.dropFirst(), with: value) else {
        return false
      }
      members[token] = member
      self = .object(members)
      return true
    case .array(var elements):
      guard let index = Self.index(token), index < elements.count,
        elements[index].replace(tokens.dropFirst(), with: value)
      else { return false }
      self = .array(elements)
      return true
    default: return false
    }
  }

  // An array index in a pointer is "0" or digits without a leading zero.
  private static func index(_ token: String) -> Int? {
    guard token == "0" || (!token.hasPrefix("0") && !token.isEmpty) else { return nil }
    guard token.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
    return Int(token)
  }

  // The reference tokens of a pointer, unescaped. A "~" must be followed by "0" or "1".
  private static func tokens(of pointer: String) throws(FixtureError) -> [String] {
    if pointer.isEmpty { return [] }
    guard pointer.hasPrefix("/") else { throw .pointer(pointer) }
    let tokens = pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
    let escapes = tokens.flatMap {
      $0.split(separator: "~", omittingEmptySubsequences: false).dropFirst()
    }
    guard escapes.allSatisfy({ $0.hasPrefix("0") || $0.hasPrefix("1") }) else {
      throw .pointer(pointer)
    }
    return tokens.map {
      $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
    }
  }

  private static func quoted(_ string: String) -> String {
    var out = "\""
    for scalar in string.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\n": out += "\\n"
      case "\r": out += "\\r"
      case "\t": out += "\\t"
      case "\u{08}": out += "\\b"
      case "\u{0C}": out += "\\f"
      case "\u{00}"..."\u{1F}":
        out += "\\u00" + (scalar.value < 0x10 ? "0" : "") + String(scalar.value, radix: 16)
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out + "\""
  }
}

extension JSONValue: Decodable {
  /// Decodes any JSON value. Throws a `DecodingError` only for input that is not JSON.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Int.self) {
      self = .integer(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }
}
