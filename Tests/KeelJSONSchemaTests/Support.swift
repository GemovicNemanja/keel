import KeelFixtures

@testable import KeelJSONSchema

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
}

/// The schema refusal `body` throws, or nil when it throws none.
func refusal<T>(_ body: () throws(JSONSchemaError) -> T) -> JSONSchemaError? {
  do {
    _ = try body()
    return nil
  } catch {
    return error
  }
}

/// The failure validating `instance` against `schema` throws, or nil for a valid instance.
func failure(_ schema: String, _ instance: String) throws -> JSONSchemaFailure? {
  let schema = try JSONSchema(JSON(schema))
  let instance = try JSON(instance)
  do {
    try schema.validate(instance)
    return nil
  } catch {
    return error
  }
}

/// A test's own failure, with what it found.
struct Unexpected: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}
