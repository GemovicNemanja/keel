import Foundation
import KeelFixtures
import Testing

@testable import KeelDesignConfig

/// Keel's spec folder, read from this checkout.
func spec() throws -> SpecFolder {
  try SpecFolder.keel()
}

/// A configuration from JSON text in a test, which must not be refused.
func configuration(_ text: String) throws(DesignFileError) -> DesignConfiguration {
  try DesignConfiguration(data: Data(text.utf8))
}

/// Resolves an override written as JSON text over Keel's default.
func resolve(_ text: String) throws -> (design: ResolvedDesign, diagnostics: [DesignDiagnostic]) {
  DesignResolver.resolve(try configuration(#"{"formatVersion": 1, "# + text + "}"))
}

/// The refusal that `body` throws, or nil when it reads the file.
func refusal<T>(_ body: () throws(DesignFileError) -> T) -> DesignFileError? {
  do {
    _ = try body()
    return nil
  } catch {
    return error
  }
}

/// A diagnostic in one line, so a set of them compares in any order and prints readably.
func line(_ diagnostic: DesignDiagnostic) -> String {
  [diagnostic.severity.rawValue, diagnostic.code, diagnostic.path, diagnostic.appearance ?? "-"]
    .joined(separator: " ")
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

/// A resolved value in the form fixtures write it: colours canonical, numbers as JSON reads them.
func fixtureForm(_ value: Resolved?) -> JSONValue {
  func number(_ value: Double) -> JSONValue {
    value.rounded() == value && abs(value) < 1e15 ? .integer(Int(value)) : .number(value)
  }
  switch value {
  case nil: return .null
  case .color(let color)?: return .string(color.hex)
  case .number(let value)?: return number(value)
  case .names(let names)?: return .array(names.map(JSONValue.string))
  case .levels(let levels)?: return .array(levels.map(number))
  case .colors(let colors)?: return .array(colors.map { .string($0.hex) })
  case .shadow(let shadow)?:
    return .object([
      "x": number(shadow.x), "y": number(shadow.y), "blur": number(shadow.blur),
      "spread": number(shadow.spread), "color": .string(shadow.color.hex),
    ])
  }
}

extension ResolvedDesign {
  /// The resolved value at a key path in one appearance, in fixture form.
  func value(_ path: String, _ appearance: DesignAppearance) -> JSONValue {
    fixtureForm(tokens(appearance).values.table[path])
  }
}
