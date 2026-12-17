# 0003 Consumers pin an exact version

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions

## Context

Every consumer takes three things from Keel at some version: the Swift products, the corpora its tests run, and the tooling it vendors. SwiftPM lets a manifest depend on a version range (`package(url:from:)`, which accepts every version up to the next major), an exact version (`package(url:exact:)`), a branch, a revision or a local path. Keel is 0.x while its API settles, and under 0.x a breaking change bumps the minor version (record 0001, decision 6), so a range up to the next major also admits breaking releases.

## Options

1. **A version range** (`from:`, or up to the next minor). Resolution may move a consumer to a newer Keel whenever someone resolves again; `Package.resolved` holds it only until the next update. Under 0.x, `from:` admits breaking releases outright, and even a patch can change a default value that a consumer's own gate (its look, its updater) wants to review.
2. **A branch or a revision.** A branch moves without review; a revision skips the signed tag and its changelog section.
3. **A local path.** Works on one Mac only: it breaks CI and every other worktree.
4. **An exact version** of a signed release tag, with `Package.resolved` committed.

## Decision

Option 4. A consumer depends on Keel with `.package(url:exact:)` at a signed `v<version>` tag and commits `Package.resolved`. A committed consumer manifest never points at a range, a branch, a revision or a local path.

- **Tooling and corpora follow the same pin.** `tooling/sync.sh <version>` vendors the tooling at the same tag, with a hash list the consumer's checks verify; Swift consumers read the corpora through `KeelFixtures` at the pinned version, and other consumers vendor them at that tag. A consumer never mixes Keel versions.
- **A bump is a consumer pull request.** It names the versions it crosses, applies each Breaking entry of `CHANGELOG.md` in between, passes the consumer's whole check loop, and goes through the consumer's own gates for what changed.
- **Trying an unmerged change** uses `swift package edit` or a local path in an uncommitted manifest, never committed (`AGENTS.md` §11).
- **Keel tags small and often.** A Keel pull request that a consumer change waits on is tagged when it merges, so an exact pin never holds a consumer back.

## Why

- Every Keel change reaches a consumer as a reviewed diff in that consumer, which matters most while a 0.x minor may break.
- One pin for products, corpora and tooling means a consumer's tests always run the corpus its Keel code was built to pass.
- Signed tags are what the release process verifies and the changelog describes; pinning anything else bypasses both.

## Consequences

- `README.md` shows the exact-version dependency; `AGENTS.md` §9 and `PLAN.md` §4.2 state the rule for contributors.
- Keel never relies on a consumer picking up a fix by resolving again: a fix that a consumer needs reaches it through a bump.
- Releases stay frequent and each has its `CHANGELOG.md` section, since every consumer change that waits on Keel waits on a tag.
