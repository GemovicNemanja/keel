# Agent rules — KeelMCP

`KeelMCP` is a hand-rolled MCP server on standard input and output: it frames newline-delimited JSON-RPC, answers both protocol eras one message at a time, and refuses every malformed message with a fault from the registry.
It implements `spec/jsonrpc/README.md`, its fault registry and its transcripts, the transport half of the `KeelMCP` row of `PLAN.md` §2.1, and record 0008, which keeps it free of any third-party dependency.

## Purpose

- `MCPServerConfiguration`: the app's identity, instructions, handshake and stateless revisions and the cache hints of `server/discover`; nothing has a default.
- `MCPServer.handle(line:)`: one line in, at most one message out, in the order of checks the contract lists; `initialize` with negotiation, `ping`, `server/discover`, calls before `initialize`, the stateless era's `resultType` and `_meta` identity.
- `MCPStdio.run`: reads lines through `LineFramer`, answers each before the next, and returns an `Outcome` the app turns into its exit status.

## Boundaries

- **Platforms:** Linux and Darwin. Foundation for `JSONEncoder`, and `read`, `write`, `poll` and `signal` from Darwin, Glibc or Musl behind `#if canImport`.
- **Depends on:** `KeelJSONSchema`, for its `JSON` value and reader. **Must not depend on:** a third-party package, the official MCP Swift SDK included (record 0008), or another Keel product. Its tests use `KeelFixtures`.
- **Sign-off gates:** Public API for every public symbol; `spec/jsonrpc/` is a contract (a changed outcome or fault is Breaking). Independent review for every change to the protocol handling (`AGENTS.md` §7).
- Messages: only the fault registry's, in `Fault`, which a test checks against `spec/jsonrpc/faults.json` both ways. Nothing is written to standard error; logging is the app's.

## Public API

- `MCPServerConfiguration`: its eight properties and `init`.
- `MCPServer`: `init(_:)`, `configuration`, `handle(line:)`.
- `MCPStdio`: `defaultMaximumLineBytes`, `run(_:input:output:maximumLineBytes:)`, `Outcome` with `endOfInput`, `outputClosed`, `readFailed(errno:)`, `writeFailed(errno:)`.

## Availability

- Nothing newer than macOS 15.

## Test expectations

- `Tests/KeelMCPTests/`. `CorpusTests` runs every transcript of `spec/jsonrpc/fixtures/` through `MCPStdio.run` from its input bytes to every line written, checks each fault answer against the registry's code, message and data schema, and that every fault is reached by a case.
- `LineFramerTests` cuts the stream at every read boundary, puts the limit's LF in the crossing read, reads with a limit of `Int.max`, and shows each byte is searched once; `StdioTests` covers end of input on a pipe, a closed output with the input still open, failed reads and writes, and non-blocking descriptors; `ServerTests` covers what the configuration changes and what the reader refuses.
- Run `swift test` with a Swift 6.0 toolchain too (the `swift:6.0` Linux container): keep `try` out of `#expect`.

## Gotchas

- `MCPStdio.run` sets the process to ignore `SIGPIPE`: Linux has no per-descriptor way to turn a write to a closed pipe into `EPIPE`.
- `JSON(parsing:)` uses `JSONDecoder`, which accepts a trailing comma and keeps one value of a repeated member; the corpus has no case that depends on either. It reads `1.0` as the integer 1, so that id echoes as `1`, and an integer outside `Int`'s range as a number, so that id is `id_invalid`.
- The framer never holds more than the limit and one byte of a line, plus one read, so a hostile client cannot grow its buffer; a line refused as too long is dropped byte by byte until its LF.
- Every answer is encoded with sorted members and unescaped slashes, so equal answers are equal bytes on every platform.

## When to update this file

- `spec/jsonrpc/` changes a check, an era rule or a fault, or a public symbol is added or changed.
