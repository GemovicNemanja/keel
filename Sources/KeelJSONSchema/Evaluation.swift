// One validation of an instance against a checked schema. Each check throws the first failure, in
// the order spec/jsonschema/README.md gives, so every implementation reports the same pointer.
struct Evaluation {
  let root: JSON
  let patterns: [String: Pattern]

  // `via` is the keyword that applied `schema`, which a `false` schema fails with.
  func check(_ schema: JSON, _ instance: JSON, at: String, via: String) throws(JSONSchemaFailure) {
    let members: [String: JSON]
    switch schema {
    case .bool(true): return
    case .object(let object): members = object
    default: throw JSONSchemaFailure(pointer: at, keyword: via)
    }
    if case .string(let reference) = members["$ref"] {
      try check(root.value(at: reference.dropFirst()) ?? .bool(true), instance, at: at, via: "$ref")
    }
    if let types = members["type"], !Self.has(instance, types) { throw fail(at, "type") }
    if let expected = members["const"], !Self.same(expected, instance) { throw fail(at, "const") }
    if case .array(let values) = members["enum"],
      !values.contains(where: { Self.same($0, instance) })
    {
      throw fail(at, "enum")
    }
    try combinations(members, instance, at: at)
    switch instance {
    case .object(let object): try self.object(members, object, at: at)
    case .array(let items): try array(members, items, at: at)
    case .string(let text): try string(members, text, at: at)
    case .integer(let value): try number(members, Double(value), at: at)
    case .number(let value): try number(members, value, at: at)
    case .null, .bool: return
    }
  }

  private func passes(_ schema: JSON, _ instance: JSON, at: String) -> Bool {
    do {
      try check(schema, instance, at: at, via: "")
      return true
    } catch {
      return false
    }
  }

  private func combinations(_ members: [String: JSON], _ instance: JSON, at: String)
    throws(JSONSchemaFailure)
  {
    if case .array(let all) = members["allOf"] {
      for schema in all { try check(schema, instance, at: at, via: "allOf") }
    }
    if case .array(let any) = members["anyOf"],
      !any.contains(where: { passes($0, instance, at: at) })
    {
      throw fail(at, "anyOf")
    }
    if case .array(let one) = members["oneOf"],
      one.lazy.filter({ passes($0, instance, at: at) }).count != 1
    {
      throw fail(at, "oneOf")
    }
    if let not = members["not"], passes(not, instance, at: at) { throw fail(at, "not") }
    if let condition = members["if"] {
      let branch = passes(condition, instance, at: at) ? "then" : "else"
      if let schema = members[branch] { try check(schema, instance, at: at, via: branch) }
    }
  }

  private func object(_ members: [String: JSON], _ object: [String: JSON], at: String)
    throws(JSONSchemaFailure)
  {
    if case .array(let required) = members["required"] {
      for case .string(let name) in required where object[name] == nil {
        throw fail(at, "required")
      }
    }
    if case .object(let dependent) = members["dependentRequired"] {
      for name in Pointer.sorted(dependent.keys) where object[name] != nil {
        guard case .array(let needed) = dependent[name] else { continue }
        for case .string(let other) in needed where object[other] == nil {
          throw fail(at, "dependentRequired")
        }
      }
    }
    if let limit = members["maxProperties"]?.count, object.count > limit {
      throw fail(at, "maxProperties")
    }
    if let limit = members["minProperties"]?.count, object.count < limit {
      throw fail(at, "minProperties")
    }
    let properties = members["properties"]
    for name in Pointer.sorted(object.keys) {
      guard let value = object[name] else { continue }
      let member = at + "/" + Pointer.escape(name)
      if let names = members["propertyNames"] {
        try check(names, .string(name), at: member, via: "propertyNames")
      }
      if case .object(let schemas) = properties, let schema = schemas[name] {
        try check(schema, value, at: member, via: "properties")
      } else if let additional = members["additionalProperties"] {
        try check(additional, value, at: member, via: "additionalProperties")
      }
    }
  }

  private func array(_ members: [String: JSON], _ items: [JSON], at: String)
    throws(JSONSchemaFailure)
  {
    if let limit = members["minItems"]?.count, items.count < limit { throw fail(at, "minItems") }
    if let limit = members["maxItems"]?.count, items.count > limit { throw fail(at, "maxItems") }
    if members["uniqueItems"] == .bool(true) {
      for index in items.indices
      where items[..<index].contains(where: { Self.same($0, items[index]) }) {
        throw fail("\(at)/\(index)", "uniqueItems")
      }
    }
    if let each = members["items"] {
      for (index, item) in items.enumerated() {
        try check(each, item, at: "\(at)/\(index)", via: "items")
      }
    }
    if let contains = members["contains"], !items.contains(where: { passes(contains, $0, at: at) })
    {
      throw fail(at, "contains")
    }
  }

  private func string(_ members: [String: JSON], _ text: String, at: String)
    throws(JSONSchemaFailure)
  {
    let length = text.unicodeScalars.count
    if let limit = members["minLength"]?.count, length < limit { throw fail(at, "minLength") }
    if let limit = members["maxLength"]?.count, length > limit { throw fail(at, "maxLength") }
    if case .string(let source) = members["pattern"], patterns[source]?.matches(text) != true {
      throw fail(at, "pattern")
    }
  }

  private func number(_ members: [String: JSON], _ value: Double, at: String)
    throws(JSONSchemaFailure)
  {
    if let limit = members["minimum"]?.double, value < limit { throw fail(at, "minimum") }
    if let limit = members["maximum"]?.double, value > limit { throw fail(at, "maximum") }
    if let limit = members["exclusiveMinimum"]?.double, value <= limit {
      throw fail(at, "exclusiveMinimum")
    }
    if let limit = members["exclusiveMaximum"]?.double, value >= limit {
      throw fail(at, "exclusiveMaximum")
    }
  }

  private func fail(_ pointer: String, _ keyword: String) -> JSONSchemaFailure {
    JSONSchemaFailure(pointer: pointer, keyword: keyword)
  }

  private static func has(_ instance: JSON, _ types: JSON) -> Bool {
    switch types {
    case .string(let name): return has(instance, name)
    case .array(let names):
      return names.contains {
        if case .string(let name) = $0 { has(instance, name) } else { false }
      }
    default: return false
    }
  }

  private static func has(_ instance: JSON, _ name: String) -> Bool {
    switch (name, instance) {
    case ("null", .null), ("boolean", .bool), ("object", .object), ("array", .array),
      ("string", .string), ("number", .integer), ("number", .number), ("integer", .integer):
      return true
    case ("integer", .number(let value)): return value.isFinite && value.rounded() == value
    default: return false
    }
  }

  // JSON Schema equality: numbers compare by value, so `1` and `1.0` are the same.
  static func same(_ left: JSON, _ right: JSON) -> Bool {
    switch (left, right) {
    case (.integer(let a), .number(let b)), (.number(let b), .integer(let a)): return Double(a) == b
    case (.array(let a), .array(let b)): return a.count == b.count && zip(a, b).allSatisfy(same)
    case (.object(let a), .object(let b)):
      return a.count == b.count
        && a.allSatisfy { name, value in b[name].map { same(value, $0) } ?? false }
    default: return left == right
    }
  }
}

extension JSON {
  // A non-negative integer limit, as the checked schema holds it.
  fileprivate var count: Int? { if case .integer(let value) = self { value } else { nil } }

  fileprivate var double: Double? {
    switch self {
    case .integer(let value): Double(value)
    case .number(let value): value
    default: nil
    }
  }
}
