import Foundation

/// A JSON value: a schema, an instance to validate, or a bundled schema.
///
/// A number with no fractional part that fits in `Int` reads as `.integer`; every other number
/// reads as `.number`. An object's member order is not kept, since JSON gives it no meaning. The
/// synthesized equality is structural, so `.integer(1)` and `.number(1)` differ; the validator
/// compares numbers by value (`spec/jsonschema/README.md`, Numbers).
public enum JSON: Sendable, Hashable {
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
  case array([JSON])
  /// An object.
  case object([String: JSON])

  /// The deepest nesting of arrays and objects `init(parsing:)` reads.
  static let maxDepth = 128

  /// Parses one UTF-8 JSON document with Foundation's `JSONDecoder`. Throws
  /// `JSONSchemaError.notJSON` when the decoder refuses the bytes, and
  /// `JSONSchemaError.nestedTooDeep` when they nest arrays and objects more than 128 deep: the
  /// limit keeps decoding and validation within a small stack. The decoder also reads a trailing
  /// comma in an array or object, and keeps one value of a repeated member name.
  public init(parsing bytes: [UInt8]) throws(JSONSchemaError) {
    guard Self.depth(of: bytes) <= Self.maxDepth else { throw .nestedTooDeep }
    do {
      self = try JSONDecoder().decode(JSON.self, from: Data(bytes))
    } catch {
      throw .notJSON(reason: String(describing: error))
    }
  }

  // The deepest nesting of brackets and braces outside strings. Malformed input is left to the
  // decoder, which refuses it.
  private static func depth(of bytes: [UInt8]) -> Int {
    var (depth, deepest) = (0, 0)
    var (inString, escaped) = (false, false)
    for byte in bytes {
      if inString {
        if escaped {
          escaped = false
        } else if byte == UInt8(ascii: "\\") {
          escaped = true
        } else if byte == UInt8(ascii: "\"") {
          inString = false
        }
        continue
      }
      switch byte {
      case UInt8(ascii: "\""): inString = true
      case UInt8(ascii: "["), UInt8(ascii: "{"):
        depth += 1
        deepest = max(deepest, depth)
      case UInt8(ascii: "]"), UInt8(ascii: "}"): depth -= 1
      default: break
      }
    }
    return deepest
  }

  // The value at an RFC 6901 pointer, or nil when the pointer is malformed or names nothing.
  func value(at pointer: some StringProtocol) -> JSON? {
    if pointer.isEmpty { return self }
    guard pointer.hasPrefix("/") else { return nil }
    var current = self
    for token in pointer.dropFirst().split(separator: "/", omittingEmptySubsequences: false) {
      guard let name = Pointer.unescape(token) else { return nil }
      switch current {
      case .object(let members):
        guard let member = members[name] else { return nil }
        current = member
      case .array(let items):
        guard let index = Pointer.index(name), index < items.count else { return nil }
        current = items[index]
      default: return nil
      }
    }
    return current
  }
}

extension JSON: Codable {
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
    } else if let value = try? container.decode([JSON].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSON].self))
    }
  }

  /// Encodes the value as the JSON it holds. Throws an `EncodingError` for a number that is not
  /// finite, which JSON cannot hold.
  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .null: try container.encodeNil()
    case .bool(let value): try container.encode(value)
    case .integer(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .string(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    }
  }
}

// RFC 6901 pointer tokens.
enum Pointer {
  // A member name as a pointer token: "~" as "~0", "/" as "~1".
  static func escape(_ name: String) -> String {
    name.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
  }

  // A pointer token as the name it stands for, or nil when a "~" is not followed by "0" or "1".
  static func unescape(_ token: some StringProtocol) -> String? {
    let escapes = token.split(separator: "~", omittingEmptySubsequences: false).dropFirst()
    guard escapes.allSatisfy({ $0.hasPrefix("0") || $0.hasPrefix("1") }) else { return nil }
    return String(token).replacingOccurrences(of: "~1", with: "/")
      .replacingOccurrences(of: "~0", with: "~")
  }

  // An array index: "0" or digits without a leading zero.
  static func index(_ token: String) -> Int? {
    guard token == "0" || (!token.hasPrefix("0") && !token.isEmpty) else { return nil }
    guard token.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
    return Int(token)
  }

  // Member names in the order of their UTF-8 bytes, the order every walk takes.
  static func sorted(_ names: some Sequence<String>) -> [String] {
    names.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
  }
}
