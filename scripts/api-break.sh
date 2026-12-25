#!/usr/bin/env bash
# The API-break check behind `make api-break`, the last step of `make check` (PLAN.md §4.3).
# SwiftPM's diagnosis compares the public API of every library product with the last release tag
# reachable from HEAD. A break it reports passes only when CHANGELOG.md announces one: its
# `## Unreleased` section holds a `### Breaking` list with at least one entry, which tells a consumer
# what to change (AGENTS.md non-negotiable 1). Between the pull request that turns Unreleased into a
# release's section and that release's tag, the newest release section announces the break instead,
# when no tag has its version yet and the version is a breaking one after the last tag (AGENTS.md
# §9, Versioning). The diagnosis runs on macOS and on Linux.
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
# The perl script prints `unreleased` when the Unreleased section has a Breaking entry, and
# `release <version>` when the newest release section, the first after Unreleased, has one.
announced="$(perl -ne '
  if (/^## /) {
    if (/^## Unreleased\s*$/) { $in = "unreleased" }
    elsif (!$seen && /^## (\d+\.\d+\.\d+)(?:\s|$)/) { $in = "release $1"; $seen = 1 }
    else { $in = ""; $seen = 1 }
    $breaking = 0;
    next;
  }
  next unless $in;
  if (/^### /) { $breaking = /^### Breaking\s*$/; next }
  $found{$in} = 1 if $breaking && /^\s*[-*] \S/;
  END { print "$_\n" for sort keys %found }
' CHANGELOG.md 2>/dev/null || true)"
# breaking_after <last> <next>: whether version <next> is a breaking one after <last>, both
# <major>.<minor>.<patch>: a higher minor or major while the major is 0, else a higher major.
breaking_after() {
  local a b x y
  IFS=. read -r a b _ <<<"$1"
  IFS=. read -r x y _ <<<"$2"
  if [ "$a" -eq 0 ]; then [ "$x" -gt 0 ] || [ "$y" -gt "$b" ]; else [ "$x" -gt "$a" ]; fi
}
printf '%s\n' "$breaks"
if printf '%s\n' "$announced" | grep -qx unreleased; then
  say "the break since $tag is announced in CHANGELOG.md's Breaking entries"
  exit 0
fi
release="$(printf '%s\n' "$announced" | sed -n 's/^release //p')"
# A release section whose tag exists is an older release's, and announces nothing new.
if [ -n "$release" ] && ! git rev-parse -q --verify "refs/tags/v$release" >/dev/null; then
  if ! breaking_after "${tag#v}" "$release"; then
    fail "CHANGELOG.md's $release section announces the break since $tag, but $release is not a breaking version after it: while Keel is 0.x a break bumps the minor version, from 1.0 the major"
  fi
  say "the break since $tag is announced in CHANGELOG.md's Breaking entries of $release, the release being prepared"
  exit 0
fi
fail "a public API break since $tag that CHANGELOG.md does not announce; add a '### Breaking' entry under '## Unreleased', or under the section of the release being prepared, that says what a consumer changes, and release it as a breaking version"
