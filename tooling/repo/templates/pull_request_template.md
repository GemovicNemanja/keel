## Summary

<!-- The end state, in a few sentences. Describe what exists now, not the journey. -->

## Why

Plan ticket: <!-- the plan's ticket ID, or none -->

<!-- The problem this solves. Name the plan section, spec or decision record behind it. -->

## Test plan

<!-- The commands you ran and what you observed, including the failing case for a fix. "CI is
     green" is not a test plan. -->

## Size

<!-- Delete when no source changed. Otherwise paste the size report with the growth since the base
     branch; a raised budget says why here. -->

## Changed expectations

<!-- Delete when none: existing fixture cases whose expected outcome changed, and why. -->

## Sign-off

<!-- Delete when no gate applies. Otherwise list each gate this pull request touches and the
     specific decisions the owner must check, and add the needs-signoff label. -->

---

### Checklist

Only what no check proves; the repository's checks and CI prove the rest.

- [ ] Every new code path has tests in this pull request, and no test, fixture expectation, lint or threshold was weakened.
- [ ] Behavior matches the merged specs; a contract change is in the specs and marked for sign-off.
- [ ] Rule files this change made stale are updated in this pull request.
- [ ] No secrets, signing material, real data or real configuration in the diff, fixtures, images or output.
