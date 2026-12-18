# Agent rules — KeelMCP

`KeelMCP` is a hand-rolled MCP server on standard input and output: it frames newline-delimited JSON-RPC, answers both protocol eras one message at a time, refuses every malformed message with a fault from the registry, serves an app's tools from a registry, and assembles its guidance.
It implements `spec/jsonrpc/README.md`, its fault registry, its conformance registry and its transcripts, the `KeelMCP` row of `PLAN.md` §2.1, and record 0008, which keeps it free of any third-party dependency.

## Purpose

- `MCPServerConfiguration`: the app's identity, instructions, handshake and stateless revisions and the cache hints of `server/discover`; nothing has a default.
- `MCPServer.handle(line:)`: one line in, at most one message out, in the order of checks the contract lists; `initialize` with negotiation, `ping`, `server/discover`, calls before `initialize`, the stateless era's `resultType` and `_meta` identity.
- `MCPStdio.run`: reads lines through `LineFramer`, answers each before the next, and returns an `Outcome` the app turns into its exit status.
- `MCPTool` and `MCPServer.init(_:tools:pageSize:)`: the registry, checked once; `tools/list` in pages with every annotation, `tools/call` with the contract's checks before dispatch, every answer, an error included, checked against the output schema, and the answer mirrored as one text block (`MCPServer+Tools.swift`).
- `MCPGuidance`: the orientation and sections, checked against their caps once; `document(sections:)` assembles the document an app's guidance tool returns. The app sends `orientation` as its `instructions`.

## Boundaries

- **Platforms:** Linux and Darwin. Foundation for `JSONEncoder`, and `read`, `write`, `poll` and `signal` from Darwin, Glibc or Musl behind `#if canImport`.
- **Depends on:** `KeelJSONSchema`, for its `JSON` value and reader. **Must not depend on:** a third-party package, the official MCP Swift SDK included (record 0008), or another Keel product. Its tests use `KeelFixtures`.
- **Sign-off gates:** Public API for every public symbol; `spec/jsonrpc/` is a contract (a changed outcome or fault is Breaking). Independent review for every change to the protocol handling (`AGENTS.md` §7).
- Messages: only the fault registry's, in `Fault`, which a test checks against `spec/jsonrpc/faults.json` both ways. Nothing is written to standard error; logging is the app's.

## Public API

- `MCPServerConfiguration`: its eight properties and `init`.
- `MCPServer`: `init(_:)`, `init(_:tools:pageSize:)`, `configuration`, `handle(line:)`.
- `MCPTool` (its six descriptive properties and `init`), `MCPToolAnnotations`, `MCPToolCall`, `MCPToolResult` (a throwing `init`), `MCPToolError`.
- `MCPGuidance` (`orientation`, `sections`, `init`, `document(sections:)`), `MCPGuidanceSection`, `MCPGuidanceError`.
- `MCPStdio`: `defaultMaximumLineBytes`, `run(_:input:output:maximumLineBytes:)`, `Outcome` with `endOfInput`, `outputClosed`, `readFailed(errno:)`, `writeFailed(errno:)`.

## Availability

- Nothing newer than macOS 15.

## Test expectations

- `Tests/KeelMCPTests/`. `CorpusTests` runs every transcript of `spec/jsonrpc/fixtures/` through `MCPStdio.run` from its input bytes to every line written, the tool and guidance transcripts against a server built from `spec/jsonrpc/conformance.json` (`ConformanceRegistry` in `Support.swift`), the others against a server with no tool.
  It checks each fault answer against the registry's code, message and data schema, each `tools/call` result's text block against its `structuredContent`, and that every fault is reached by a case.
- `ToolTests` covers the tools and registries refused when made, a server without tools or pages, every other method on a server with tools, what a handler receives and when it runs, answers checked against the output schema, names matched byte for byte, the mirror's bytes and answers that are not JSON.
  `GuidanceTests` covers each cap at and past its bound, byte counting with escapes, section ids, the sections a document carries and ids compared byte for byte.
- `LineFramerTests` cuts the stream at every read boundary, puts the limit's LF in the crossing read, reads with a limit of `Int.max`, and shows each byte is searched once; `StdioTests` covers end of input on a pipe, a closed output with the input still open, failed reads and writes, and non-blocking descriptors; `ServerTests` covers what the configuration changes and what the reader refuses.
- Run `swift test` with a Swift 6.0 toolchain too (the `swift:6.0` Linux container): keep `try` out of `#expect`.

## Gotchas

- `MCPStdio.run` sets the process to ignore `SIGPIPE`: Linux has no per-descriptor way to turn a write to a closed pipe into `EPIPE`.
- `JSON(parsing:)` uses `JSONDecoder`, which accepts a trailing comma and keeps one value of a repeated member; the corpus has no case that depends on either. It reads `1.0` as the integer 1, so that id echoes as `1`, and an integer outside `Int`'s range as a number, so that id is `id_invalid`.
- The framer never holds more than the limit and one byte of a line, plus one read, so a hostile client cannot grow its buffer; a line refused as too long is dropped byte by byte until its LF.
- Every answer is encoded with sorted members and unescaped slashes, so equal answers are equal bytes on every platform. A tool's text block and a section's `bytes` use the same encoder (`MCPStdio.encode`), so they match the contract's compact JSON.
- Swift's `String` equality is canonical equivalence, so `"\u{212A}" == "K"`. A tool name is looked up only when it is ASCII, and guidance ids are compared as UTF-8 bytes, so a request matches only the bytes it names.
- A handler runs inside `handle(line:)`, on the calling thread: a slow tool holds every later line, as the one-at-a-time contract requires.
- JSON cannot hold a number that is not finite, so `MCPToolResult.init` refuses one, and `MCPTool.init` refuses a schema holding one; nothing else the server writes is built from an app's values.

## When to update this file

- `spec/jsonrpc/` changes a check, an era rule, a tool or guidance rule, or a fault, or a public symbol is added or changed.
