#!/usr/bin/env bash
# Vendors Keel's tooling at one release into a repository, or verifies a vendored copy.
#
#   sync.sh [--from <keel>] <version> [<root>]   copies tooling/ at the tag v<version> into
#                                                <root>/scripts/keel/, with VERSION and SHA256SUMS
#   sync.sh --verify [<root>]                    refuses a vendored file that differs from SHA256SUMS,
#                                                a listed file that is missing and an unlisted one
#
# <keel> is a Keel clone holding the tag: the repository this script is in when it is a Keel
# checkout, otherwise give --from. <root> is the git work tree around the current folder by default.
# The tag must be an annotated tag. The copy replaces scripts/keel/ whole, so a file a release drops
# goes too; VERSION holds the version and the commit it came from, and SHA256SUMS the SHA-256 of
# every other file, sorted by path. A vendored file is never edited: the conventions runner refuses
# one whose hash differs, and a new version comes only through this script.
set -euo pipefail
export LC_ALL=C

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
die() { echo "sync: $*" >&2; exit 1; }
usage() { echo "usage: sync.sh [--from <keel>] <version> [<root>] | sync.sh --verify [<root>]" >&2; exit 2; }

verify() {
  local root="$1"
  [ -d "$root/scripts/keel" ] || die "$root holds no scripts/keel/ to verify"
  (cd "$root" && perl -I"$HERE/lib" -MKeelTooling -e '
    my @problems = KeelTooling::vendored_problems("scripts/keel");
    print STDERR "sync: $_\n" for @problems;
    exit(@problems ? 1 : 0);') || exit 1
  echo "sync: scripts/keel/ matches its SHA256SUMS ($(cut -d ' ' -f 1 "$root/scripts/keel/VERSION"))"
}

if [ "${1:-}" = --verify ]; then
  [ $# -le 2 ] || usage
  verify "$(cd "${2:-$(git rev-parse --show-toplevel)}" && pwd)"
  exit 0
fi

FROM=""
if [ "${1:-}" = --from ]; then
  [ $# -ge 2 ] || usage
  FROM="$2"
  shift 2
fi
[ $# -ge 1 ] && [ $# -le 2 ] || usage
VERSION="$1"
printf '%s' "$VERSION" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || die "give the version as <major>.<minor>.<patch>, without the v"
ROOT="$(cd "${2:-$(git rev-parse --show-toplevel)}" && pwd -P)" || die "no folder ${2:-}"
if [ -z "$FROM" ]; then
  # Only a Keel clone holds this script at tooling/sync.sh; a vendored copy names its source.
  top="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$top" ] && [ "$(cd "$top" && pwd -P)/tooling" = "$HERE" ] || die "this copy is not in a Keel clone; give --from <keel>"
  FROM="$top"
fi
TAG="v$VERSION"
[ "$(git -C "$FROM" cat-file -t "refs/tags/$TAG" 2>/dev/null || true)" = tag ] \
  || die "$FROM holds no annotated tag $TAG; fetch Keel's tags, or name a released version"
COMMIT="$(git -C "$FROM" rev-parse "$TAG^{commit}")"
git -C "$FROM" cat-file -e "$COMMIT:tooling/sync.sh" 2>/dev/null || die "$TAG of $FROM holds no tooling/"
[ "$(cd "$FROM" && pwd -P)" != "$ROOT" ] || die "the root is the Keel clone itself"

stage="$(mktemp -d "${TMPDIR:-/tmp}/keel-sync.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
git -C "$FROM" archive --format=tar "$COMMIT" tooling | tar -x -C "$stage"
printf '%s %s\n' "$VERSION" "$COMMIT" > "$stage/tooling/VERSION"
perl -I"$stage/tooling/lib" -MKeelTooling -e 'chdir $ARGV[0] or die; print KeelTooling::hash_list(".")' "$stage/tooling" > "$stage/SHA256SUMS"
mv "$stage/SHA256SUMS" "$stage/tooling/SHA256SUMS"

mkdir -p "$ROOT/scripts"
rm -rf "$ROOT/scripts/keel"
mv "$stage/tooling" "$ROOT/scripts/keel"
echo "sync: vendored Keel $VERSION ($COMMIT) into scripts/keel/"
verify "$ROOT"
