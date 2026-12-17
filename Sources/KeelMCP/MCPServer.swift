import KeelJSONSchema

/// A dual-era MCP server (`spec/jsonrpc/README.md`): one line in, at most one JSON-RPC message
/// out. It reads and writes no stream itself, so `MCPStdio` and a test's in-process client drive
/// the same code, one message at a time.
///
/// A request with no protocol revision in its `_meta` belongs to the handshake era, which starts
/// with `initialize`; one naming a stateless revision carries its client in its `_meta`, and its
/// result carries `resultType` and the server's identity.
public struct MCPServer: Sendable {
  /// The identity, instructions, revisions and cache hints the server answers with.
  public let configuration: MCPServerConfiguration
  // The handshake revision `initialize` agreed, or nil before a successful one.
  private(set) var negotiatedRevision: String?

  static let versionKey = "io.modelcontextprotocol/protocolVersion"
  static let capabilitiesKey = "io.modelcontextprotocol/clientCapabilities"
  static let clientInfoKey = "io.modelcontextprotocol/clientInfo"
  static let serverInfoKey = "io.modelcontextprotocol/serverInfo"

  /// A server that has not been initialized.
  public init(_ configuration: MCPServerConfiguration) {
    self.configuration = configuration
  }

  /// Handles one line from the client, without its LF, and returns the message to write, or nil
  /// for a line that gets no answer: a blank line, a notification or a response. Never throws:
  /// every fault is a JSON-RPC error message.
  public mutating func handle(line: some Collection<UInt8>) -> JSON? {
    let bytes = Array(line)
    if bytes.allSatisfy({ $0 == 0x20 || $0 == 0x09 || $0 == 0x0D }) { return nil }
    guard let message = try? JSON(parsing: bytes) else { return Fault.notJSON.answer(id: .null) }
    return handle(message: message)
  }

  // The checks of spec/jsonrpc/README.md, Messages, in order.
  mutating func handle(message: JSON) -> JSON? {
    guard case .object(let members) = message else { return Fault.notAnObject.answer(id: .null) }
    if members["method"] == nil, members["result"] != nil || members["error"] != nil {
      return nil
    }
    let echoed: JSON =
      switch members["id"] {
      case .string(let id)?: .string(id)
      case .integer(let id)?: .integer(id)
      default: .null
      }
    guard members["jsonrpc"] == .string("2.0") else {
      return Fault.jsonrpcInvalid.answer(id: echoed)
    }
    guard case .string(let method)? = members["method"] else {
      return Fault.methodMissing.answer(id: echoed)
    }
    guard members["id"] != nil else { return nil }
    guard echoed != .null else { return Fault.idInvalid.answer(id: .null) }
    let params: [String: JSON]
    switch members["params"] {
    case nil, .null?: params = [:]
    case .object(let object)?: params = object
    default: return Fault.paramsInvalid.answer(id: echoed)
    }
    do {
      let result = try answer(method: method, params: params)
      return .object(["jsonrpc": .string("2.0"), "id": echoed, "result": result])
    } catch {
      return error.fault.answer(id: echoed, data: error.data)
    }
  }

  enum Era: Equatable {
    case handshake
    case stateless
  }

  mutating func answer(method: String, params: [String: JSON]) throws(Refusal) -> JSON {
    switch try era(of: params) {
    case .handshake:
      return try handshake(method: method, params: params)
    case .stateless:
      let result = try stateless(method: method)
      guard case .object(var members) = result else { return result }
      members["resultType"] = .string("complete")
      members["_meta"] = .object([Self.serverInfoKey: serverInfo])
      return .object(members)
    }
  }

  // spec/jsonrpc/README.md, Eras.
  func era(of params: [String: JSON]) throws(Refusal) -> Era {
    guard case .object(let meta)? = params["_meta"], let named = meta[Self.versionKey] else {
      return .handshake
    }
    guard case .string(let revision) = named, !revision.isEmpty else {
      throw Refusal(fault: .metaInvalid, data: .object(["member": .string(Self.versionKey)]))
    }
    if configuration.handshakeRevisions.contains(revision) { return .handshake }
    guard configuration.statelessRevisions.contains(revision) else {
      throw Refusal(
        fault: .versionUnsupported,
        data: .object([
          "supported": .array(supported.map(JSON.string)), "requested": .string(revision),
        ]))
    }
    guard case .object = meta[Self.capabilitiesKey] else {
      throw Refusal(fault: .metaInvalid, data: .object(["member": .string(Self.capabilitiesKey)]))
    }
    if let info = meta[Self.clientInfoKey] {
      guard case .object(let fields) = info, case .string? = fields["name"],
        case .string? = fields["version"]
      else {
        throw Refusal(fault: .metaInvalid, data: .object(["member": .string(Self.clientInfoKey)]))
      }
    }
    return .stateless
  }

  mutating func handshake(method: String, params: [String: JSON]) throws(Refusal) -> JSON {
    switch method {
    case "initialize":
      guard let newest = configuration.handshakeRevisions.first else {
        throw Self.notFound(method)
      }
      guard negotiatedRevision == nil else { throw Refusal(fault: .alreadyInitialized) }
      var revision = newest
      if case .string(let asked)? = params["protocolVersion"],
        configuration.handshakeRevisions.contains(asked)
      {
        revision = asked
      }
      negotiatedRevision = revision
      var result: [String: JSON] = [
        "protocolVersion": .string(revision), "capabilities": capabilities,
        "serverInfo": serverInfo,
      ]
      if let instructions = configuration.instructions {
        result["instructions"] = .string(instructions)
      }
      return .object(result)
    case "ping":
      return .object([:])
    case "server/discover":
      throw Self.notFound(method)
    default:
      guard negotiatedRevision != nil else { throw Refusal(fault: .notInitialized) }
      throw Self.notFound(method)
    }
  }

  func stateless(method: String) throws(Refusal) -> JSON {
    guard method == "server/discover" else { throw Self.notFound(method) }
    var result: [String: JSON] = [
      "supportedVersions": .array(supported.map(JSON.string)), "capabilities": capabilities,
      "ttlMs": .integer(configuration.cacheMilliseconds),
      "cacheScope": .string(configuration.cacheScope),
    ]
    if let instructions = configuration.instructions {
      result["instructions"] = .string(instructions)
    }
    return .object(result)
  }

  // Every served revision: the stateless ones, then the handshake ones, each newest first.
  var supported: [String] {
    configuration.statelessRevisions.filter { !configuration.handshakeRevisions.contains($0) }
      + configuration.handshakeRevisions
  }

  // What the server serves beyond the methods of the contract: nothing.
  var capabilities: JSON { .object([:]) }

  var serverInfo: JSON {
    var info: [String: JSON] = [
      "name": .string(configuration.name), "version": .string(configuration.version),
    ]
    if let title = configuration.title { info["title"] = .string(title) }
    return .object(info)
  }

  static func notFound(_ method: String) -> Refusal {
    Refusal(fault: .methodNotFound, data: .object(["method": .string(method)]))
  }
}
