# Agent rules — KeelText

`KeelText` makes text from files inert before an app shows it or returns it to an agent, decides which link schemes may be followed, and diffs two versions of a text line by line within a bound, with the hunks a reader is shown.
It implements the `KeelText` row of `PLAN.md` §2.1: the escaping rule and the line diff are ported with their tests.

## Purpose

- `InertText.escape(_:keeping:)`: control characters as `\xHH` per UTF-8 byte; format characters, default-ignorable code points and the line and paragraph separators as `\u{hhhh}`; the scalars the caller keeps (a tab, a line feed) as they are.
- `InertText.allowsLink(_:schemes:)`: a destination's scheme is in the caller's list, compared without regard to case.
- `LineDiff`: every line of both versions, kept, removed or added, over `Array.difference(from:)`, and `hunks(context:)` with gap rows.

## Boundaries

- **Platforms:** Linux and Darwin. The Swift standard library only; no Foundation import, no `#if`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package.
- **Sign-off gates:** Public API for every public symbol and for the escaped set, which every consumer's output depends on.
- Messages: none. What an app shows for a gap, a refused link or an escape is its own wording.

## Public API

- `InertText`: `escape(_:keeping:)`, `allowsLink(_:schemes:)`.
- `LineDiff`: `init(before:after:limit:)`, `defaultLimit`, `lines`, `hunks(context:)`; `LineDiff.Change`, `LineDiff.Line` with `change` and `index`, `LineDiff.Row` with `line` and `gap(from:)`.

## Availability

- Nothing newer than macOS 15. `Array.difference(from:)` is in the standard library since macOS 10.15.

## Test expectations

- `Tests/KeelTextTests/`. `InertTextTests` writes out the ends of every escaped range and the code point just outside each, never reading the escaper's table, so a range that moves fails a case; it also covers kept scalars, joined sequences, combining marks and the link schemes.
- `LineDiffTests` carries the origin's diff and hunk cases, the limit with its removed-then-added fallback, and lines of any `Equatable` type.

## Gotchas

- The escaped set is a fixed table (Unicode 17.0), not `Unicode.Scalar.Properties`, whose answers follow the running system's Unicode version and would differ between macOS and Linux.
- The escape works on `String`, so it never sees bytes that are not UTF-8; a caller that reads bytes decodes them first.
- `Array.difference(from:)` costs about (N + M) times the number of changes; the limit counts the lines between the shared start and end. Raise it only with a measurement in the pull request.
- On a tie a removal comes before the addition that replaces it; the walk over the difference keeps that order.

## When to update this file

- A public symbol is added or changed, the escaped set changes, or the diff's bound or ordering changes.
