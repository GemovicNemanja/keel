/// Why a document could not be read, a schema was refused or a bundle could not be made
/// (`spec/jsonschema/README.md`, Refused schemas and Bundling). Every case but `notJSON` and
/// `nestedTooDeep` means the schema is wrong, not the instance.
public enum JSONSchemaError: Error, Sendable, Equatable {
  /// The bytes are not one JSON value; the reason is the decoder's.
  case notJSON(reason: String)
  /// The bytes nest arrays and objects more than 128 deep.
  case nestedTooDeep
  /// A schema uses a keyword outside the subset, at this JSON pointer into the schema.
  case unsupportedKeyword(at: String)
  /// A keyword's value has the wrong shape, or a value in a schema's place is not a schema, at
  /// this JSON pointer into the schema.
  case invalidValue(at: String)
  /// A `pattern` does not compile, at this JSON pointer into the schema.
  case invalidPattern(at: String)
  /// A `$ref` names nothing, or, in a validated schema, a value that is not a schema: for a
  /// validated schema, at this JSON pointer into it; for a bundle, at `<document>#<pointer>`, or
  /// the root reference itself.
  case unresolvedReference(at: String)
  /// A reference cycle never descends into the instance; the `$ref` that closes it, at this JSON
  /// pointer into the schema.
  case referenceCycle(at: String)
  /// A bundle reaches a `$ref` that names something other than a `$defs` entry, at
  /// `<document>#<pointer>`.
  case notADefinition(at: String)
}

/// Where an instance fails its schema (`spec/jsonschema/README.md`, Where a failure is reported).
public struct JSONSchemaFailure: Error, Sendable, Equatable {
  /// The JSON pointer into the instance where the failure is reported.
  public let pointer: String
  /// The keyword whose check failed, such as `required` or `pattern`. A `false` schema fails
  /// with the keyword that applied it, such as `additionalProperties` or `items`, and with an
  /// empty keyword when it is the whole schema.
  public let keyword: String
}
