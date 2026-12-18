import Foundation
import KeelJSONSchema

/// One tool of a server's registry (`spec/jsonrpc/README.md`, Tools): what `tools/list` says
/// about it and the handler `tools/call` runs once its arguments pass its input schema.
public struct MCPTool: Sendable {
  /// The tool's name on the wire.
  public let name: String
  /// The tool's title, for people.
  public let title: String
  /// The tool's description, for the model.
  public let description: String
  /// The JSON Schema of the tool's arguments, as `tools/list` returns it.
  public let inputSchema: JSON
  /// The JSON Schema of the tool's `structuredContent`, as `tools/list` returns it.
  public let outputSchema: JSON
  /// The four hints `tools/list` returns for the tool.
  public let annotations: MCPToolAnnotations
  let input: JSONSchema
  let output: JSONSchema
  let handler: @Sendable (MCPToolCall) -> MCPToolResult

  /// A tool with its schemas checked once. `handler` runs on the calling thread, one call at a
  /// time, only with arguments that pass `inputSchema`; an answer reporting no error that fails
  /// `outputSchema` is refused to the client with the fault `answer_invalid` in its place.
  ///
  /// Throws `nameInvalid` for a name outside 1 to 128 ASCII letters, digits, `_`, `-` and `.`;
  /// `inputSchemaInvalid` or `outputSchemaInvalid` for a schema outside the subset of
  /// `spec/jsonschema/`, with the validator's refusal, or, with none, for a schema whose root
  /// does not have `type` `"object"` or that holds a number that is not finite.
  public init(
    name: String, title: String, description: String, inputSchema: JSON, outputSchema: JSON,
    annotations: MCPToolAnnotations,
    handler: @escaping @Sendable (MCPToolCall) -> MCPToolResult
  ) throws(MCPToolError) {
    guard (1...128).contains(name.utf8.count), name.utf8.allSatisfy(Self.allowed) else {
      throw .nameInvalid(name)
    }
    do {
      input = try Self.schema(inputSchema)
    } catch {
      throw .inputSchemaInvalid(tool: name, reason: error.reason)
    }
    do {
      output = try Self.schema(outputSchema)
    } catch {
      throw .outputSchemaInvalid(tool: name, reason: error.reason)
    }
    self.name = name
    self.title = title
    self.description = description
    self.inputSchema = inputSchema
    self.outputSchema = outputSchema
    self.annotations = annotations
    self.handler = handler
  }

  // An ASCII letter, a digit, "_", "-" or ".".
  private static func allowed(_ byte: UInt8) -> Bool {
    switch byte {
    case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
      UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "-"),
      UInt8(ascii: "."):
      true
    default: false
    }
  }

  // Why a tool's schema is refused: the validator's refusal, or nil for one it accepts.
  private struct Refused: Error {
    let reason: JSONSchemaError?
  }

  // A schema the validator accepts, whose root describes an object and which JSON can hold.
  private static func schema(_ schema: JSON) throws(Refused) -> JSONSchema {
    guard case .object(let members) = schema, members["type"] == .string("object"),
      schema.nonFinitePointer == nil
    else { throw Refused(reason: nil) }
    do {
      return try JSONSchema(schema)
    } catch {
      throw Refused(reason: error)
    }
  }

  // The entry `tools/list` returns for the tool.
  var listing: JSON {
    .object([
      "name": .string(name), "title": .string(title), "description": .string(description),
      "inputSchema": inputSchema, "outputSchema": outputSchema,
      "annotations": .object([
        "readOnlyHint": .bool(annotations.readOnlyHint),
        "destructiveHint": .bool(annotations.destructiveHint),
        "idempotentHint": .bool(annotations.idempotentHint),
        "openWorldHint": .bool(annotations.openWorldHint),
      ]),
    ])
  }
}

/// MCP's four tool annotations, every one set, because the protocol's defaults are the cautious
/// ones. They describe a tool to a client; the server never checks them.
public struct MCPToolAnnotations: Sendable, Hashable {
  /// The tool changes nothing.
  public var readOnlyHint: Bool
  /// A call may replace or remove something that exists.
  public var destructiveHint: Bool
  /// Repeating a call with the same arguments has no further effect.
  public var idempotentHint: Bool
  /// The tool reaches beyond what the server holds.
  public var openWorldHint: Bool

  /// Annotations with all four hints.
  public init(
    readOnlyHint: Bool, destructiveHint: Bool, idempotentHint: Bool, openWorldHint: Bool
  ) {
    self.readOnlyHint = readOnlyHint
    self.destructiveHint = destructiveHint
    self.idempotentHint = idempotentHint
    self.openWorldHint = openWorldHint
  }
}

/// A call a tool's handler answers: the tool's name and the arguments, which passed its input
/// schema.
public struct MCPToolCall: Sendable, Hashable {
  /// The name of the tool called.
  public let name: String
  /// The arguments as the client sent them: an empty object when it sent none or `null`.
  public let arguments: [String: JSON]

  /// A call of the tool `name` with `arguments`.
  public init(name: String, arguments: [String: JSON]) {
    self.name = name
    self.arguments = arguments
  }
}

/// A tool's answer: the object `tools/call` returns as `structuredContent` and mirrors as one
/// text block, and whether it reports an error.
public struct MCPToolResult: Sendable, Hashable {
  /// The answer's object.
  public let structuredContent: [String: JSON]
  /// Whether the answer reports an error; `tools/call` returns it as `isError`.
  public let isError: Bool

  /// An answer of `structuredContent`. Throws `answerNotFinite`, naming its JSON pointer, for a
  /// number that is not finite, which JSON cannot hold.
  public init(structuredContent: [String: JSON], isError: Bool) throws(MCPToolError) {
    if let pointer = JSON.object(structuredContent).nonFinitePointer {
      throw .answerNotFinite(at: pointer)
    }
    self.structuredContent = structuredContent
    self.isError = isError
  }

  // The `tools/call` result: the object, its one text block and `isError`.
  var result: [String: JSON] {
    let object = JSON.object(structuredContent)
    let text = String(decoding: MCPStdio.encode(object), as: UTF8.self)
    return [
      "content": .array([.object(["type": .string("text"), "text": .string(text)])]),
      "structuredContent": object, "isError": .bool(isError),
    ]
  }
}

/// Why a tool, a registry or an answer was refused.
public enum MCPToolError: Error, Sendable, Equatable {
  /// A tool name outside 1 to 128 ASCII letters, digits, `_`, `-` and `.`.
  case nameInvalid(String)
  /// A tool name already taken by an earlier tool of the registry.
  case nameRepeated(String)
  /// The tool's input schema, refused by the validator for `reason`, or, with no reason, a
  /// schema whose root does not have `type` `"object"` or that holds a number that is not finite.
  case inputSchemaInvalid(tool: String, reason: JSONSchemaError?)
  /// The tool's output schema, refused as for `inputSchemaInvalid`.
  case outputSchemaInvalid(tool: String, reason: JSONSchemaError?)
  /// A page size below 1.
  case pageSizeInvalid(Int)
  /// An answer holding a number that is not finite, at this JSON pointer into it.
  case answerNotFinite(at: String)
}

extension JSON {
  // The JSON pointer of the first number that is not finite, members by name, or nil.
  var nonFinitePointer: String? {
    switch self {
    case .number(let value): return value.isFinite ? nil : ""
    case .array(let items):
      for (index, item) in items.enumerated() {
        if let inner = item.nonFinitePointer { return "/\(index)\(inner)" }
      }
      return nil
    case .object(let members):
      for name in members.keys.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
        if let inner = members[name]?.nonFinitePointer {
          return "/\(Self.token(name))\(inner)"
        }
      }
      return nil
    case .null, .bool, .integer, .string: return nil
    }
  }

  // A member name as a JSON pointer token.
  private static func token(_ name: String) -> String {
    name.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
  }
}
