import KeelJSONSchema

// The faults of spec/jsonrpc/faults.json, each with its JSON-RPC code and its message. A test
// checks this table against the registry, both ways.
enum Fault: String, CaseIterable, Sendable {
  case alreadyInitialized = "already_initialized"
  case answerInvalid = "answer_invalid"
  case argumentsInvalid = "arguments_invalid"
  case idInvalid = "id_invalid"
  case jsonrpcInvalid = "jsonrpc_invalid"
  case lineTooLong = "line_too_long"
  case metaInvalid = "meta_invalid"
  case methodMissing = "method_missing"
  case methodNotFound = "method_not_found"
  case notAnObject = "not_an_object"
  case notInitialized = "not_initialized"
  case notJSON = "not_json"
  case paramsInvalid = "params_invalid"
  case paramsMemberInvalid = "params_member_invalid"
  case toolUnknown = "tool_unknown"
  case versionUnsupported = "version_unsupported"

  var code: Int {
    switch self {
    case .notJSON: -32700
    case .methodNotFound: -32601
    case .answerInvalid: -32603
    case .argumentsInvalid, .metaInvalid, .paramsInvalid, .paramsMemberInvalid, .toolUnknown:
      -32602
    case .versionUnsupported: -32022
    case .alreadyInitialized, .idInvalid, .jsonrpcInvalid, .lineTooLong, .methodMissing,
      .notAnObject, .notInitialized:
      -32600
    }
  }

  var message: String {
    switch self {
    case .alreadyInitialized: "The session is already initialized."
    case .answerInvalid: "The tool's answer does not match its output schema."
    case .argumentsInvalid: "The arguments do not match the tool's input schema."
    case .idInvalid: "A request's id is a string or an integer."
    case .jsonrpcInvalid: "A message's jsonrpc member is \"2.0\"."
    case .lineTooLong: "The message is longer than the server reads."
    case .metaInvalid: "A member of the request's _meta is missing or invalid."
    case .methodMissing: "A request names its method as a string."
    case .methodNotFound: "The server does not implement this method."
    case .notAnObject: "A message is one JSON-RPC object."
    case .notInitialized:
      "Initialize the session first, or name a protocol version in the request's _meta."
    case .notJSON: "The message is not JSON."
    case .paramsInvalid: "A request's params is an object."
    case .paramsMemberInvalid: "A member of the request's params is missing or invalid."
    case .toolUnknown: "The server offers no tool by this name."
    case .versionUnsupported: "The server does not serve this protocol version."
    }
  }

  // The JSON-RPC error answering a request with this fault.
  func answer(id: JSON, data: JSON? = nil) -> JSON {
    var error: [String: JSON] = ["code": .integer(code), "message": .string(message)]
    if let data { error["data"] = data }
    return .object(["jsonrpc": .string("2.0"), "id": id, "error": .object(error)])
  }
}

// A fault a request ran into, with the data of this occurrence.
struct Refusal: Error {
  let fault: Fault
  var data: JSON? = nil
}
