import Foundation
import KeelFixtures
import KeelYAML
import Testing

@testable import KeelSettings

struct Unexpected: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

/// Keel's spec folder, read from this checkout.
func spec() throws -> SpecFolder {
  try SpecFolder.keel()
}

/// The profile file `spec/yaml/profiles/<name>.json` as a profile.
func profile(_ name: String) throws -> YAMLProfile {
  let rules = try spec().json("yaml/profiles/\(name).json")["rules"]
  func option(_ rule: String) throws -> YAMLProfile.Option {
    guard let option = rules?[rule]?.string.flatMap(YAMLProfile.Option.init) else {
      throw Unexpected("\(name): no \(rule)")
    }
    return option
  }
  guard let mark = rules?["byte-order-mark"]?.string.flatMap(YAMLProfile.ByteOrderMark.init),
    let kinds = rules?["error-kinds"]?.string.flatMap(YAMLProfile.ErrorKinds.init)
  else { throw Unexpected("\(name): no byte-order-mark or error-kinds") }
  return YAMLProfile(
    byteOrderMark: mark, null: try option("null"), exponents: try option("exponents"),
    plainDates: try option("plain-dates"), flowPlainColon: try option("flow-plain-colon"),
    multiLineFlow: try option("multi-line-flow"),
    multiLineScalars: try option("multi-line-scalars"),
    foldedScalars: try option("folded-scalars"), keepChomping: try option("keep-chomping"),
    errorKinds: kinds)
}

/// A reader under the named profile, deep enough for any settings file a test writes.
func reader(_ name: String) throws -> YAMLReader {
  YAMLReader(profile: try profile(name), maxDepth: 16)
}

/// A setting's value as a case writes it in JSON.
func settingValue(_ json: JSONValue) throws -> SettingValue {
  switch json {
  case .bool(let flag): return .boolean(flag)
  case .integer(let number): return .integer(number)
  case .number(let number): return .number(number)
  case .string(let text): return .text(text)
  case .array(let items):
    return .list(
      try items.map { item in
        guard let text = item.string else { throw Unexpected("a list item that is no string") }
        return text
      })
  default: throw Unexpected("no setting value: \(json)")
  }
}

/// The strings of a JSON array.
func strings(_ json: JSONValue?) throws -> [String] {
  try (json?.array ?? []).map { item in
    guard let text = item.string else { throw Unexpected("not a string: \(item)") }
    return text
  }
}

/// The JSON text of a fixture's value. Member order and number spelling carry no meaning here.
func jsonText(_ value: JSONValue) throws -> String {
  switch value {
  case .null: return "null"
  case .bool(let value): return value ? "true" : "false"
  case .integer(let value): return String(value)
  case .number(let value): return String(value)
  case .string(let value): return String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
  case .array(let items): return "[" + (try items.map(jsonText)).joined(separator: ",") + "]"
  case .object(let members):
    let pairs = try members.map { try jsonText(.string($0.key)) + ":" + jsonText($0.value) }
    return "{" + pairs.joined(separator: ",") + "}"
  }
}

/// A catalogue entry written as JSON text in a test, read alone.
func entry(_ text: String) throws -> SettingsKey {
  try JSONDecoder().decode(SettingsKey.self, from: Data(text.utf8))
}

/// The error `body` throws, or nil when it returns.
func caught<E: Error, T>(_ body: () throws(E) -> T) -> E? {
  do {
    _ = try body()
    return nil
  } catch {
    return error
  }
}
