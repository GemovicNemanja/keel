#!/usr/bin/env bash
# The API-break check behind `make api-break`, the last step of `make check` (PLAN.md §4.3).
# SwiftPM's diagnosis compares the public API of every library product with the last release tag
# reachable from HEAD. A break it reports passes only when CHANGELOG.md announces one: its
# `## Unreleased` section holds a `### Breaking` list with at least one entry, which tells a consumer
# what to change (AGENTS.md non-negotiable 1). The diagnosis runs on macOS and on Linux.
#
#   scripts/api-break.sh
#
# SWIFT names the swift executable (default: swift), so the convention test can stand one in.
set -euo pipefail
export LC_ALL=C
cd "$(git rev-parse --show-toplevel)"
# git sets GIT_DIR, GIT_INDEX_FILE and the like for every hook it runs. The pre-commit hooks drop
# them before `make check` (tooling/lib/hook-env.sh); this check drops them too, for a hook that
# doesn't, because SwiftPM checks the tag out with git of its own, which must not inherit them. git
# finds this repository again from the folder alone.
unset $(git rev-parse --local-env-vars)

SWIFT="${SWIFT:-swift}"
say() { printf 'api-break: %s\n' "$*"; }
fail() { printf 'api-break: %s\n' "$*" >&2; exit 1; }

if [ ! -f Package.swift ]; then
  say "skipped, the repository has no Package.swift"
  exit 0
fi
# A shallow clone lacks the tags, and a check that found none would pass every break.
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  fail "the clone is shallow, so the last release tag can't be found; fetch the whole history (CI: fetch-depth 0)"
fi
tag="$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' HEAD 2>/dev/null || true)"
if [ -z "$tag" ]; then
  say "skipped, no release tag v<major>.<minor>.<patch> is reachable from HEAD"
  exit 0
fi
if ! git cat-file -e "$tag:Package.swift" 2>/dev/null; then
  say "skipped, the last release tag $tag has no Package.swift"
  exit 0
fi

status=0
out="$("$SWIFT" package diagnose-api-breaking-changes "$tag" 2>&1)" || status=$?
if [ "$status" -eq 0 ]; then
  say "no breaking change since $tag"
  exit 0
fi
# SwiftPM exits non-zero both for a break and for a diagnosis that could not run; only the first
# prints a count of breaking changes.
if ! printf '%s\n' "$out" | grep -Eq '^[0-9]+ breaking changes? detected in '; then
  printf '%s\n' "$out" | tail -n 20 >&2
  fail "the diagnosis against $tag failed before it could compare the API; fix the error above"
fi

breaks="$(printf '%s\n' "$out" | grep -E '^[0-9]+ breaking changes? detected in |^ +.*API breakage: ' || true)"
announced="$(perl -ne '
  if (/^## /) { $in = /^## Unreleased\s*$/; $breaking = 0; next }
  next unless $in;
  if (/^### /) { $breaking = /^### Breaking\s*$/; next }
  if ($breaking && /^\s*[-*] \S/) { print "yes\n"; exit }
' CHANGELOG.md 2>/dev/null || true)"
printf '%s\n' "$breaks"
if [ "$announced" != yes ]; then
  fail "a public API break since $tag that CHANGELOG.md does not announce; add a '### Breaking' entry under '## Unreleased' that says what a consumer changes, and release it as a breaking version"
fi
say "the break since $tag is announced in CHANGELOG.md's Breaking entries"
