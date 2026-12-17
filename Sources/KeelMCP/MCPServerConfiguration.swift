/// What an MCP server says about itself and which protocol revisions it serves
/// (`spec/jsonrpc/README.md`, Eras). Every value is the app's: `KeelMCP` decides none of them.
public struct MCPServerConfiguration: Sendable, Hashable {
  /// The server's `name` in `serverInfo`.
  public var name: String
  /// The server's `title` in `serverInfo`, for display, or nil to send none.
  public var title: String?
  /// The server's `version` in `serverInfo`.
  public var version: String
  /// The text `initialize` and `server/discover` return as `instructions`, or nil to send none.
  public var instructions: String?
  /// The handshake-era revisions the server serves, newest first, such as `"2025-11-25"`. With
  /// none, `initialize` is a method the server does not implement. A revision in both lists is a
  /// handshake revision.
  public var handshakeRevisions: [String]
  /// The stateless-era revisions the server serves, newest first, such as `"2026-07-28"`. With
  /// none, every request naming a stateless revision gets `version_unsupported`.
  public var statelessRevisions: [String]
  /// The `ttlMs` cache hint of `server/discover`: how many milliseconds a client may reuse it.
  public var cacheMilliseconds: Int
  /// The `cacheScope` cache hint of `server/discover`: who may reuse it, `"private"` for the
  /// client that asked or `"public"` for any client, as the stateless revisions define it.
  public var cacheScope: String

  /// A configuration with the server's identity, instructions, revisions and cache hints.
  public init(
    name: String, title: String? = nil, version: String, instructions: String? = nil,
    handshakeRevisions: [String], statelessRevisions: [String], cacheMilliseconds: Int,
    cacheScope: String
  ) {
    self.name = name
    self.title = title
    self.version = version
    self.instructions = instructions
    self.handshakeRevisions = handshakeRevisions
    self.statelessRevisions = statelessRevisions
    self.cacheMilliseconds = cacheMilliseconds
    self.cacheScope = cacheScope
  }
}
