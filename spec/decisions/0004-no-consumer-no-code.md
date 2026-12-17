# 0004 No consumer, no code

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions

## Context

A shared foundation invites building ahead: a package because the plan lists it, a parameter because some app might want it, an extension point because the next product will surely need one. Every public symbol Keel ships must then stay compatible for every consumer, or break only with a breaking version and migration notes (`AGENTS.md` non-negotiable 1), whether or not anyone calls it, and an API shaped without a caller tends to fit no caller. Record 0001 (decision 2) also rules that every generic Swift utility lives in Keel from the start rather than being incubated in a consumer, so Keel needs a rule for when such a utility may land.

## Options

1. **Build the planned set up front,** then let consumers adopt it. Fast to start, but the API is guessed, and unused surface still costs compatibility.
2. **Incubate in a consumer and extract later.** The API is shaped by real use, but the code moves twice, the extraction competes with product work, and it contradicts record 0001.
3. **Build in Keel, each piece together with the consumer change that uses it.** The API is shaped by a real caller from its first version, and nothing is kept compatible that nobody calls.

## Decision

Option 3. A package, public symbol, parameter, option or configuration key lands in Keel only when a consumer change is ready to use it.

- **Described, never named.** The Keel pull request's Consumer section describes that change in generic words ("the first consumer's settings reader"); the consumer's own plan holds the mapping.
- **Prepared together.** The consumer change is prepared beside the Keel change and opened once the Keel tag exists, never against an unmerged Keel branch (record 0003).
- **Smallest surface.** Cross-target internals use `package` access, never `public`; a symbol is public only when a consumer calls it.
- **Nothing for later.** No scaffolding, extension point or placeholder ahead of the code that uses it; what waits is listed in `PLAN.md` §7 and built only when a consumer's plan asks. A Rust crate is added only when a Rust consumer asks for one.
- **Removal follows need.** A package or symbol whose last consumer need is dropped is removed in the next breaking release, with migration notes.
- **Sequenced so the consumer never waits.** Keel's tickets land and are tagged before the consumer change that needs them starts (`PLAN.md` §6.3).

## Why

- The first real use is the best review an API gets; a symbol written for an imagined caller is usually wrong for the real one.
- Under exact pins and a compatibility promise, every unused public symbol is a cost paid by every consumer on every bump.
- Building in Keel from the start, beside the consumer change, keeps record 0001's rule without a later extraction.

## Consequences

- The pull request template's Consumer section is required for every change that adds a capability, and `AGENTS.md` non-negotiable 9 states the rule.
- A ticket in `PLAN.md` that adds a package, public symbol, parameter or key names, in its Needed by column, the first consumer need that waits for it, and is not started without one. Tickets that build Keel's own rules, checks and records name the tickets they serve instead.
- A product in `PLAN.md` §2.1 whose consumer need disappears before it is built is not built, and the plan is changed to say so under the Plan gate.
