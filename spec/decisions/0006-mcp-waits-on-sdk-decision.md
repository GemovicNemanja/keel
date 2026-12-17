# 0006 KeelMCP waits on the MCP SDK decision

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions

## Context

`KeelMCP` is planned as a stdio MCP server ported from an existing hand-rolled implementation, with the stateless protocol era added new (`PLAN.md` §2.1). The official MCP Swift SDK offers much of the transport. Choosing between them changes Keel's dependency graph: Keel has no third-party dependency (record 0002), and the SDK would become the one every consumer inherits. The choice needs evidence from a real server, not a guess, and the first consumer runs a spike that builds its server both ways and compares them (`PLAN.md` §8.2).

## Options

1. **Build `KeelMCP` hand-rolled now** and revisit if the SDK proves better. Work done before the evidence may be thrown away, and a public API shaped one way is costly to reshape.
2. **Adopt the SDK now.** Takes on a dependency, its transitive graph and its release pace before anyone has checked that it covers both protocol eras, Linux and Keel's floor.
3. **Wait for the comparison,** with a default if it is inconclusive, and build only what holds either way.

## Decision

Option 3.

- **What waits.** The tickets that build `KeelMCP`, its JSON-RPC transcripts in `spec/jsonrpc/` included, start only once the comparison's result is recorded as a Keel decision record. A consumer trial counts as a dependency once its result is such a record (`PLAN.md` §6.1).
- **What the comparison answers.** Whether the SDK, at an exact version, gives every transport behaviour `PLAN.md` §2.1 lists for `KeelMCP` (newline-delimited JSON-RPC on stdio with logs on stderr, exit 0 on EOF or a broken pipe, both protocol eras, faults, `ping`, negotiation, call-before-initialize), builds and tests on Linux and on macOS 15 in Swift 6 strict concurrency, starts within the first consumer's stated budget, and what it adds to every consumer's dependency graph.
- **The default.** If the comparison is inconclusive, `KeelMCP` is hand-rolled as planned.
- **If the SDK wins.** `KeelMCP` keeps argument validation, schema bundling, registry-driven `tools/list`, `structuredContent` mirroring and guidance assembly, and wraps the SDK for the transport. The SDK becomes Keel's one third-party dependency, pinned exactly, and that record states whether it brings native code, network access or a build plugin (`AGENTS.md` §4).
- **What does not wait.** `KeelJSONSchema` and `KeelText` serve the server either way and proceed on their own dependencies.

The result record decides; this record only fixes what waits, the default and what holds in both outcomes.

## Why

- The evidence is cheap to get and arrives before the consumer's server work starts, which comes late in its core work (`PLAN.md` §6.3), so waiting costs the consumer nothing.
- A dependency reaches every app that adopts Keel; it is taken on only with evidence that it pays for itself.
- Keeping validation, bundling and guidance in Keel in both outcomes means the pieces consumers rely on most do not depend on the answer.

## Consequences

- `PLAN.md` lists the MCP SDK decision as a dependency of the first `KeelMCP` ticket and keeps the question open in §8.2 until the result record merges.
- The result record updates `PLAN.md` (§2.1's origin and dependency columns, §8.2) and, if the SDK wins, the dependency rule's one exception, in the same pull request.
