# 0008 KeelMCP is hand-rolled, and the MCP Swift SDK is only a test client

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions, Plan

## Context

Record 0006 made `KeelMCP` wait for a comparison between a hand-rolled stdio server and one built on the official MCP Swift SDK, and named the questions it answers. The first consumer app ran that comparison on 2026-12-17; this record states its result in Keel's terms.

**What was compared.** Two servers with the same three test tools, the same registry, annotations, argument validation, result envelope and text mirror, all from one shared source file, so only the transport and the protocol eras differed:

- **Hand-rolled:** the design `PLAN.md` §2.1 plans for `KeelMCP`, ported from an existing implementation: one message at a time, with the stateless era added. No dependency.
- **SDK:** the SDK's `Server` and `StdioTransport` at exactly 1.0.0 (tagged 2026-12-16), configured for the same three revisions, with handlers over the shared registry.

A harness drove each as a child process through 7 golden transcripts (46 steps), 10 transport checks, the SDK's own `Client` in its automatic mode (`server/discover`) and its handshake mode, startup timing and probes. It ran on macOS 27.2.1 (Apple M4 Pro, Xcode 27.0, Swift 6.4, built for a macOS 15.0 deployment target) and in the `swift:6.2` Linux container (Swift 6.2.4, aarch64).

**What it found**, against record 0006's questions:

| Question | Hand-rolled | SDK 1.0.0 |
|---|---|---|
| Newline-delimited JSON-RPC on stdio, logs on stderr | Yes, with CRLF, split writes, a 1 MiB line and a last line without its newline | Yes, except that a last line without its newline is dropped at end of input |
| Exit 0 at end of input | Yes, after answering every request it read | Yes, but it cancels the requests still running: of 21 requests written just before end of input, 16 were answered |
| Exit 0 on a broken pipe | Yes, at once | No: it runs until end of input unless wrapped |
| Both eras, negotiation, `-32022`, `ping`, call-before-initialize, the four JSON-RPC faults | Yes | Yes (strict mode; a fault with a pointer needs its server-error case) |
| Order of answers | Arrival order, one at a time | Each request in its own task, so 50 pipelined calls came back out of order |
| Linux, Swift 6 strict concurrency, warnings as errors | Yes; 3 s clean release build | Yes; 91 s clean release build |
| Toolchain floor | Swift 6.0 | Swift 6.2.3, the SDK's tools version |
| Golden transcripts on macOS and Linux; the SDK's `Client` in both modes | All pass | All pass |

| Measure | Hand-rolled | SDK 1.0.0 |
|---|---|---|
| Startup on macOS, spawn to the answer to `initialize`, median / p95 of 200 release runs | 2.7 / 3.2 ms | 6.2 / 7.2 ms |
| Peak memory on macOS | 6.2 MiB | 12.2 MiB |
| Code for the transport and eras | 306 lines | 77 lines, plus the library |
| Resolved packages | 0 | 9, of which only the SDK is pinned exactly; the rest float until a consumer's `Package.resolved` pins them |
| Native code; network code linked | None; none | libyaml and a system shim, BoringSSL on Linux; an HTTP client transport linking `NSURLSession`, Network.framework and Security |
| Stripped binary, macOS / Linux | 154 KB / 167 KB | 9.1 MB / 12.3 MB |

Both servers answered within a 50 ms startup budget everywhere. Not verified: real agent hosts against either server (hosts are the owner's to drive), a macOS 15 machine (both ran only on macOS 27.2.1, built for 15.0) and the SDK's own test suite.

## Options

1. **Wrap the SDK** for the transport, as record 0006 allows if it wins.
2. **Hand-roll `KeelMCP`**, record 0006's default, and use the SDK only to test it.

## Decision

Option 2.

- **No third-party dependency.** `KeelMCP` is hand-rolled, and Keel's package depends on no third-party package (record 0002). The SDK is never a dependency of Keel's root package, a test target's included: SwiftPM resolves every dependency a package declares, so even a test-only dependency would reach every consumer's graph.
- **The SDK as a test client.** Where the SDK's `Client` drives a server built on `KeelMCP` as an independent check, it does so from a separate package that depends on Keel and on the SDK at an exact version, outside Keel's root package and outside `make check`.
- **The behaviour the comparison favoured** is the contract `spec/jsonrpc/README.md` states: one message at a time, answered in arrival order; every request read before end of input answered, a last line without its newline included, then exit 0; exit 0 at once when the client closes its end; a batch array refused.
- **Two shortcuts of the prototype are not kept.** It searched the whole buffered line for a newline after every read, which is quadratic in a line's length, and it checked the line limit once per read, so a line whose newline arrived in the read that crossed the limit was still parsed. `KeelMCP` scans each byte once and holds every line to the limit, wherever its newline falls, and a test covers the over-limit path.

## Why

- Record 0006's condition for the SDK, both eras with less code and no startup cost, is not met: it saves about 230 lines but doubles the time to the first answer and the memory.
- The saving is small and the cost recurs: every consumer would compile about 100,000 lines of Swift (about 520,000 with C on Linux) on every clean build, carry networking and cryptography a stdio server never uses, and follow the SDK's release pace and its Swift 6.2.3 floor, for a transport of about 300 lines that is already written and tested.
- The SDK's semantics differ from the planned design (concurrent handlers, answers out of order, requests dropped at end of input, no exit on a broken pipe). Each is fixable, but each fix would be code the wrapper owns.
- The SDK still earns its place: it agrees with the hand-rolled server on every transcript in both eras, and its `Client` passes against it in both modes, so it stays an independent client to test against.

## Consequences

- `PLAN.md` §2.1 keeps `KeelMCP`'s origin (a port, the stateless era new) and its one dependency, `KeelJSONSchema`, and drops the SDK as a possible exception to the dependency rule; §8.2's first question is closed by this record, and the first `KeelMCP` ticket depends on it.
- Record 0002's one possible exception does not arise, so Keel has no third-party dependency.
- `spec/jsonrpc/` is written in Keel, seeded from the comparison's transcripts and transport checks and from the origin's fault and negotiation cases, never copied.
