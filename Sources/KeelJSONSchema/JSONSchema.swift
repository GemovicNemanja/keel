import Foundation

/// A schema of the JSON Schema 2020-12 subset `spec/jsonschema/README.md` defines, checked once and
/// ready to validate instances against.
public struct JSONSchema: Sendable {
  let root: JSON
  let patterns: [String: Pattern]

  /// Checks `schema` and compiles its patterns. Throws, naming the member at fault by a JSON
  /// pointer into the schema, `unsupportedKeyword` for a keyword outside the subset,
  /// `invalidValue` for a keyword value of the wrong shape, `invalidPattern` for a pattern that
  /// does not compile, `unresolvedReference` for a `$ref` that names nothing in the schema or a
  /// value in it that is not a schema, and `referenceCycle` for references that loop without
  /// descending into the instance.
  public init(_ schema: JSON) throws(JSONSchemaError) {
    var check = Check(root: schema)
    try check.schema(schema, at: "")
    var cycles = Cycles(root: schema)
    try cycles.walk(schema, at: "")
    root = schema
    patterns = check.patterns
  }

  /// Validates `instance`. Throws the first failure in the order the contract gives
  /// (`spec/jsonschema/README.md`, Where a failure is reported).
  public func validate(_ instance: JSON) throws(JSONSchemaFailure) {
    try Evaluation(root: root, patterns: patterns).check(root, instance, at: "", via: "")
  }
}

// What a keyword's value must be.
private enum Shape {
  case schema, schemas, schemaMap, string, anything, array, names, dependencies, count, number
  case boolean, types, reference, pattern
}

private let shapes: [String: Shape] = [
  "$comment": .string, "$defs": .schemaMap, "$ref": .reference, "$schema": .string,
  "additionalProperties": .schema, "allOf": .schemas, "anyOf": .schemas, "const": .anything,
  "contains": .schema, "default": .anything, "dependentRequired": .dependencies,
  "deprecated": .boolean, "description": .string, "else": .schema, "enum": .array,
  "examples": .array, "exclusiveMaximum": .number, "exclusiveMinimum": .number, "if": .schema,
  "items": .schema, "maxItems": .count, "maxLength": .count, "maxProperties": .count,
  "maximum": .number, "minItems": .count, "minLength": .count, "minProperties": .count,
  "minimum": .number, "not": .schema, "oneOf": .schemas, "pattern": .pattern,
  "properties": .schemaMap, "propertyNames": .schema, "required": .names, "then": .schema,
  "title": .string, "type": .types, "uniqueItems": .boolean,
]

private let typeNames: Set<String> = [
  "null", "boolean", "object", "array", "number", "string", "integer",
]

// The keywords whose schemas apply to the same instance, so a reference reached through them
// alone never descends into it.
private let sameInstance: Set<String> = ["allOf", "anyOf", "oneOf", "not", "if", "then", "else"]

// The whole-schema check: keywords, value shapes, references, patterns.
private struct Check {
  let root: JSON
  var patterns: [String: Pattern] = [:]

  mutating func schema(_ node: JSON, at pointer: String) throws(JSONSchemaError) {
    if case .bool = node { return }
    guard case .object(let members) = node else { throw .invalidValue(at: pointer) }
    for name in Pointer.sorted(members.keys) {
      let at = pointer + "/" + Pointer.escape(name)
      guard let shape = shapes[name] else { throw .unsupportedKeyword(at: at) }
      guard let value = members[name] else { continue }
      try keyword(value, shape, at: at)
    }
  }

  private mutating func keyword(_ value: JSON, _ shape: Shape, at: String)
    throws(JSONSchemaError)
  {
    switch (shape, value) {
    case (.schema, _): try schema(value, at: at)
    case (.schemas, .array(let items)) where !items.isEmpty:
      for (index, item) in items.enumerated() { try schema(item, at: "\(at)/\(index)") }
    case (.schemaMap, .object(let members)):
      for name in Pointer.sorted(members.keys) {
        if let member = members[name] { try schema(member, at: at + "/" + Pointer.escape(name)) }
      }
    case (.reference, .string(let reference)):
      guard reference.hasPrefix("#"), root.value(at: reference.dropFirst()) != nil,
        Self.namesSchema(reference.dropFirst())
      else { throw .unresolvedReference(at: at) }
    case (.pattern, .string(let source)):
      guard let compiled = Pattern(source) else { throw .invalidPattern(at: at) }
      patterns[source] = compiled
    case (.types, .string(let name)) where typeNames.contains(name): return
    case (.types, .array(let names)) where !names.isEmpty:
      for name in names {
        guard case .string(let name) = name, typeNames.contains(name) else {
          throw .invalidValue(at: at)
        }
      }
    case (.dependencies, .object(let members)):
      guard members.values.allSatisfy(Self.isNames) else { throw .invalidValue(at: at) }
    case (.names, _) where Self.isNames(value): return
    case (.count, .integer(let count)) where count >= 0: return
    case (.number, .integer), (.number, .number), (.string, .string), (.boolean, .bool): return
    case (.array, .array), (.anything, _): return
    default: throw .invalidValue(at: at)
    }
  }

  // Whether a pointer to a value names a schema: the root, or a value a keyword holds as a schema.
  // A value inside `const`, `required` or another keyword's data is never checked as a schema, so
  // a reference into it could loop without the cycle check seeing it.
  private static func namesSchema(_ pointer: Substring) -> Bool {
    var holds = Shape.schema
    for token in pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst() {
      switch holds {
      case .schema:
        guard let name = Pointer.unescape(token), let shape = shapes[name] else { return false }
        holds = shape
      case .schemas, .schemaMap: holds = .schema
      default: return false
      }
    }
    return holds == .schema
  }

  private static func isNames(_ value: JSON) -> Bool {
    guard case .array(let items) = value else { return false }
    return items.allSatisfy { if case .string = $0 { true } else { false } }
  }
}

// Reference cycles that never descend into the instance. Walks the whole schema depth-first;
// from each `$ref`, follows the references reachable without descending, and refuses the one that
// leads back to a target still being followed.
private struct Cycles {
  let root: JSON
  // Each reference target: false while it is being followed, true once it is known to end.
  var state: [String: Bool] = [:]

  mutating func walk(_ node: JSON, at pointer: String) throws(JSONSchemaError) {
    guard case .object(let members) = node else { return }
    for name in Pointer.sorted(members.keys) {
      let at = pointer + "/" + Pointer.escape(name)
      switch (shapes[name], members[name]) {
      case (.reference, .string(let reference)): try follow(reference, at: at)
      case (.schema, let value?): try walk(value, at: at)
      case (.schemas, .array(let items)):
        for (index, item) in items.enumerated() { try walk(item, at: "\(at)/\(index)") }
      case (.schemaMap, .object(let schemas)):
        for key in Pointer.sorted(schemas.keys) {
          if let schema = schemas[key] { try walk(schema, at: at + "/" + Pointer.escape(key)) }
        }
      default: continue
      }
    }
  }

  private mutating func follow(_ reference: String, at: String) throws(JSONSchemaError) {
    let target = String(reference.dropFirst())
    switch state[target] {
    case false?: throw .referenceCycle(at: at)
    case true?: return
    case nil:
      state[target] = false
      try same(root.value(at: target) ?? .bool(true), at: target)
      state[target] = true
    }
  }

  // The references a schema reaches without descending into the instance.
  private mutating func same(_ node: JSON, at pointer: String) throws(JSONSchemaError) {
    guard case .object(let members) = node else { return }
    for name in Pointer.sorted(members.keys) {
      let at = pointer + "/" + Pointer.escape(name)
      switch members[name] {
      case .string(let reference) where name == "$ref": try follow(reference, at: at)
      case .array(let items) where sameInstance.contains(name):
        for (index, item) in items.enumerated() { try same(item, at: "\(at)/\(index)") }
      case let value? where sameInstance.contains(name): try same(value, at: at)
      default: continue
      }
    }
  }
}

// A `pattern` as an ICU regular expression with ECMA-262's meaning of `$`: the end of the string,
// never before a final line break. It matches anywhere in the string unless it is anchored.
struct Pattern: Sendable {
  let expression: NSRegularExpression

  init?(_ source: String) {
    var translated = String.UnicodeScalarView()
    var (inClass, escaped) = (false, false)
    for scalar in source.unicodeScalars {
      if escaped {
        escaped = false
      } else if scalar == "\\" {
        escaped = true
      } else if scalar == "[" {
        inClass = true
      } else if scalar == "]" {
        inClass = false
      } else if scalar == "$" && !inClass {
        translated.append(contentsOf: "\\z".unicodeScalars)
        continue
      }
      translated.append(scalar)
    }
    guard let expression = try? NSRegularExpression(pattern: String(translated)) else { return nil }
    self.expression = expression
  }

  func matches(_ text: String) -> Bool {
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return expression.firstMatch(in: text, range: range) != nil
  }
}
