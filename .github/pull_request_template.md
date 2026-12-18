## Summary

<!-- The end state, in a few sentences. Describe what exists now, not the journey. -->

## Why

Plan ticket: <!-- the PLAN.md ticket ID, or none -->

<!-- The problem this solves. Name the PLAN.md section, spec or decision record behind it. -->

## Test plan

<!-- The commands you ran and what you observed, including the failing case for a fix, and the
     macOS version for Darwin-only behavior. "CI is green" is not a test plan. -->

## Public API

<!-- Write "none" when no public symbol, product, schema or corpus outcome changed. Otherwise paste
     `swift package diagnose-api-breaking-changes origin/main`, say whether the change is breaking,
     and point at its CHANGELOG.md entry and migration notes (AGENTS.md non-negotiable 1). -->

## Size

<!-- Delete when no Swift source changed. Otherwise paste `make size DIFF=origin/main`; a product
     past its budget fails it. A raised row in scripts/budgets.tsv says why here. -->

## Consumer

<!-- The consumer change that uses what this adds, prepared beside it (AGENTS.md non-negotiable
     9), described generically: "the first consumer's settings reader". Never name a consumer, its
     repository or its ticket, spike or decision IDs: this repository and its pull requests are
     public (non-negotiable 2). Write "none" for a change that adds no capability. -->

## Changed expectations

<!-- Delete when none: existing corpus or fixture cases whose expected outcome changed, and why. A
     changed corpus outcome is a breaking change. -->

## Sign-off

<!-- Delete when no gate applies (AGENTS.md §7). Otherwise list each gate this pull request touches
     and the specific decisions the owner must check, and add the needs-signoff label. -->

---

### Checklist

Only what no check proves; `make check` and CI prove the rest.

- [ ] Every new code path has tests in this pull request, and no test, fixture expectation, lint or threshold was weakened.
- [ ] Behavior matches the merged specs; a contract change is in `spec/` and marked for sign-off.
- [ ] Nothing product-specific entered the diff, the commits or this description, and no consumer is named; what one app needs is a parameter, hook or configuration value.
- [ ] Every API newer than macOS 15 is guarded and has a tested fallback.
- [ ] Every public change has a `///` comment and a `CHANGELOG.md` entry.
- [ ] A decision record accompanies any architectural decision, new package, new dependency or spike result.
- [ ] Rule files this change made stale are updated: `AGENTS.md`, package `AGENTS.md` files, `docs/agent-guide.md`.
- [ ] No secrets, signing material, real data or real configuration in the diff, fixtures, images or output: this repository is public.
- [ ] `make test` ran on a Mac when the change touches a package marked Darwin, and `make test-macos` when that package has a `MacOS…` suite.
- [ ] `make snapshots` ran and each image was looked at when a design primitive or component looks different.
