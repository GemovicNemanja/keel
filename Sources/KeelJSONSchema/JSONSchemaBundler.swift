/// Bundles a schema that references other schema documents into one self-contained schema, whose
/// `$defs` holds every definition it reaches under a name no other definition shares
/// (`spec/jsonschema/README.md`, Bundling).
public struct JSONSchemaBundler: Sendable {
  let documents: [String: JSON]

  /// A bundler over `documents`, each keyed by its path relative to a common folder, with `/`
  /// between folders.
  public init(documents: [String: JSON]) {
    self.documents = documents
  }

  /// The schema at `root`, a path from the common folder with an optional `#` and JSON pointer,
  /// with every definition it reaches in its `$defs` and every reference rewritten to point
  /// there. Throws `unresolvedReference` for a reference that names no document, nothing in its
  /// document, or a path above the common folder, and `notADefinition` for a reference that names
  /// something other than a `$defs` entry; each names the reference's place as
  /// `<document>#<pointer>`.
  public func bundle(_ root: String) throws(JSONSchemaError) -> JSON {
    var (document, pointer) = try locate(root, from: "", at: root)
    var node = try value(document, pointer, at: root)
    var followed: Set<String> = []
    while let reference = Self.onlyReference(node) {
      guard followed.insert(document + "#" + pointer).inserted else {
        throw .unresolvedReference(at: root)
      }
      let at = document + "#" + pointer + "/$ref"
      (document, pointer) = try locate(reference, from: document, at: at)
      node = try value(document, pointer, at: at)
    }
    if case .object(var members) = node {
      members["$defs"] = nil
      node = .object(members)
    }
    var walk = Walk(bundler: self)
    try walk.collect(node, in: document, at: pointer)
    let names = walk.names(primary: document)
    var bundled = try walk.rewrite(node, in: document, at: pointer, names: names)
    guard !names.isEmpty, case .object(var members) = bundled else { return bundled }
    var definitions: [String: JSON] = [:]
    for (origin, name) in names {
      let at = "/$defs/" + Pointer.escape(origin.name)
      let content = try value(origin.document, at, at: origin.document + "#" + at)
      definitions[name] = try walk.rewrite(content, in: origin.document, at: at, names: names)
    }
    members["$defs"] = .object(definitions)
    bundled = .object(members)
    return bundled
  }

  // A reference as the document it names and the pointer into it. `at` names the reference's
  // place for a refusal.
  fileprivate func locate(_ reference: String, from holder: String, at: String)
    throws(JSONSchemaError) -> (document: String, pointer: String)
  {
    let parts = reference.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
    let path = parts.first.map(String.init) ?? ""
    let pointer = parts.count > 1 ? String(parts[1]) : ""
    if path.isEmpty { return (holder, pointer) }
    var folders = holder.split(separator: "/", omittingEmptySubsequences: false).dropLast()
    for part in path.split(separator: "/", omittingEmptySubsequences: false) {
      switch part {
      case ".": continue
      case "..":
        guard folders.popLast() != nil else { throw .unresolvedReference(at: at) }
      default: folders.append(part)
      }
    }
    let document = folders.joined(separator: "/")
    guard documents[document] != nil else { throw .unresolvedReference(at: at) }
    return (document, pointer)
  }

  fileprivate func value(_ document: String, _ pointer: String, at: String)
    throws(JSONSchemaError) -> JSON
  {
    guard let value = documents[document]?.value(at: pointer) else {
      throw .unresolvedReference(at: at)
    }
    return value
  }

  // The reference a schema consists of, when it is nothing else.
  fileprivate static func onlyReference(_ node: JSON) -> String? {
    guard case .object(let members) = node, members.count == 1,
      case .string(let reference) = members["$ref"]
    else { return nil }
    return reference
  }

  // The definition a pointer names directly, as `/$defs/<name>`.
  fileprivate static func definition(_ pointer: String) -> String? {
    guard pointer.hasPrefix("/$defs/") else { return nil }
    let token = pointer.dropFirst("/$defs/".count)
    guard !token.isEmpty, !token.contains("/") else { return nil }
    return Pointer.unescape(token)
  }
}

// A definition the bundle reaches: the document holding it and its name there.
private struct Origin: Hashable, Comparable {
  let document: String
  let name: String

  static func < (left: Origin, right: Origin) -> Bool {
    if left.name != right.name { return left.name.utf8.lexicographicallyPrecedes(right.name.utf8) }
    return left.document.utf8.lexicographicallyPrecedes(right.document.utf8)
  }
}

// Keywords whose value is data, not a schema, so a `$ref` member inside it is no reference.
private let literal: Set<String> = ["const", "enum", "default", "examples", "dependentRequired"]
// Keywords whose value maps names to schemas, so every member is a schema whatever its name.
private let schemaMaps: Set<String> = ["properties", "$defs"]

private struct Walk {
  let bundler: JSONSchemaBundler
  var reached: Set<Origin> = []

  // The definition a reference in `document` finally names: a definition that is nothing but a
  // reference to a definition of the same name elsewhere is that definition.
  func resolve(_ reference: String, in document: String, at: String)
    throws(JSONSchemaError) -> (Origin, JSON)
  {
    var (document, pointer) = try bundler.locate(reference, from: document, at: at)
    var seen: Set<String> = []
    while true {
      guard let name = JSONSchemaBundler.definition(pointer) else {
        throw .notADefinition(at: at)
      }
      let target = try bundler.value(document, pointer, at: at)
      guard seen.insert(document + "#" + pointer).inserted else {
        throw .unresolvedReference(at: at)
      }
      if let next = JSONSchemaBundler.onlyReference(target) {
        let (nextDocument, nextPointer) = try bundler.locate(next, from: document, at: at)
        if JSONSchemaBundler.definition(nextPointer) == name {
          (document, pointer) = (nextDocument, nextPointer)
          continue
        }
      }
      return (Origin(document: document, name: name), target)
    }
  }

  mutating func collect(_ node: JSON, in document: String, at pointer: String)
    throws(JSONSchemaError)
  {
    switch node {
    case .object(let members):
      for key in Pointer.sorted(members.keys) {
        guard let value = members[key], !literal.contains(key) else { continue }
        let at = pointer + "/" + Pointer.escape(key)
        if schemaMaps.contains(key), case .object(let schemas) = value {
          for name in Pointer.sorted(schemas.keys) {
            if let schema = schemas[name] {
              try collect(schema, in: document, at: at + "/" + Pointer.escape(name))
            }
          }
        } else if key == "$ref", case .string(let reference) = value {
          let (origin, target) = try resolve(reference, in: document, at: document + "#" + at)
          if reached.insert(origin).inserted {
            try collect(target, in: origin.document, at: "/$defs/" + Pointer.escape(origin.name))
          }
        } else {
          try collect(value, in: document, at: at)
        }
      }
    case .array(let items):
      for (index, item) in items.enumerated() {
        try collect(item, in: document, at: "\(pointer)/\(index)")
      }
    default: return
    }
  }

  // The name each reached definition takes (spec/jsonschema/README.md, Names).
  func names(primary: String) -> [Origin: String] {
    var groups: [String: [Origin]] = [:]
    for origin in reached.sorted() { groups[origin.name, default: []].append(origin) }
    var names: [Origin: String] = [:]
    var renamed: [Origin] = []
    for (name, origins) in groups {
      let contents = origins.map { content(of: $0) }
      let shared =
        contents.allSatisfy { $0 == contents.first } && !hasReference(contents.first ?? nil)
      if origins.count == 1 || shared {
        for origin in origins { names[origin] = name }
        continue
      }
      let ordered = origins.sorted { left, right in
        if (left.document == primary) != (right.document == primary) {
          return left.document == primary
        }
        return left.document.utf8.lexicographicallyPrecedes(right.document.utf8)
      }
      if let first = ordered.first { names[first] = name }
      renamed += ordered.dropFirst()
    }
    var taken = Set(names.values)
    for origin in renamed.sorted() {
      let base = Self.stem(origin.document) + "_" + origin.name
      var candidate = base
      var suffix = 2
      while taken.contains(candidate) {
        candidate = base + "_\(suffix)"
        suffix += 1
      }
      taken.insert(candidate)
      names[origin] = candidate
    }
    return names
  }

  func rewrite(_ node: JSON, in document: String, at pointer: String, names: [Origin: String])
    throws(JSONSchemaError) -> JSON
  {
    switch node {
    case .object(let members):
      var out: [String: JSON] = [:]
      for (key, value) in members {
        let at = pointer + "/" + Pointer.escape(key)
        if literal.contains(key) {
          out[key] = value
        } else if schemaMaps.contains(key), case .object(let schemas) = value {
          var rewritten: [String: JSON] = [:]
          for (name, schema) in schemas {
            rewritten[name] = try rewrite(
              schema, in: document, at: at + "/" + Pointer.escape(name), names: names)
          }
          out[key] = .object(rewritten)
        } else if key == "$ref", case .string(let reference) = value {
          let (origin, _) = try resolve(reference, in: document, at: document + "#" + at)
          guard let name = names[origin] else {
            throw .unresolvedReference(at: document + "#" + at)
          }
          out[key] = .string("#/$defs/" + Pointer.escape(name))
        } else {
          out[key] = try rewrite(value, in: document, at: at, names: names)
        }
      }
      return .object(out)
    case .array(let items):
      var out: [JSON] = []
      for (index, item) in items.enumerated() {
        out.append(try rewrite(item, in: document, at: "\(pointer)/\(index)", names: names))
      }
      return .array(out)
    default: return node
    }
  }

  private func content(of origin: Origin) -> JSON? {
    bundler.documents[origin.document]?.value(at: "/$defs/" + Pointer.escape(origin.name))
  }

  private func hasReference(_ node: JSON?) -> Bool {
    switch node {
    case .object(let members)?:
      return members.contains { key, value in
        if literal.contains(key) { return false }
        if schemaMaps.contains(key), case .object(let schemas) = value {
          return schemas.values.contains { hasReference($0) }
        }
        return key == "$ref" || hasReference(value)
      }
    case .array(let items)?: return items.contains { hasReference($0) }
    default: return false
    }
  }

  // A document's file name without `.schema.json` or `.json`, each character other than an ASCII
  // letter, digit or `_` written `_`.
  private static func stem(_ document: String) -> String {
    var name = String(document.split(separator: "/").last ?? "")
    for suffix in [".schema.json", ".json"] where name.hasSuffix(suffix) {
      name = String(name.dropLast(suffix.count))
      break
    }
    let scalars = name.unicodeScalars.map { scalar -> Character in
      scalar.isASCII
        && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
          || scalar == "_")
        ? Character(scalar) : "_"
    }
    return String(scalars)
  }
}
