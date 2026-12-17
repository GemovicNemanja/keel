#!/usr/bin/env bash
# Publishes one version of the public tree to the mirror as one commit on its protected branch.
#
#   publish.sh --version <version> [--ref <ref>] [--remote <url>] [--push]
#
# It exports <ref> (HEAD by default) with export.sh, refuses the tree unless check.sh --secrets
# passes, clones the mirror (the product file's public.mirror, or <url>), and commits the tree as
# the product file's public.author, with the subject "<name> <version>" and the trailer
# "<trailer>: <version>" (spec/update/README.md). Without --push it stops there and prints the clone
# it committed in; with --push it pushes the branch. Tags and release pages are not its work.
#
# It refuses a remote that is this repository's own origin, a version the mirror already holds, a
# tree identical to the last one published, and a mirror branch holding any commit without the
# trailer: the mirror receives nothing but what this script makes.
set -euo pipefail
export LC_ALL=C

KEEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"
export KEEL_ROOT="$REPO"

die() { echo "publish: $*" >&2; exit 1; }
product() { "$KEEL/product.sh" get "$1"; }

REF=HEAD
REMOTE=""
VERSION=""
PUSH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="${2:?--version needs a version}"; shift 2 ;;
    --ref) REF="${2:?--ref needs a ref}"; shift 2 ;;
    --remote) REMOTE="${2:?--remote needs a url}"; shift 2 ;;
    --push) PUSH=1; shift ;;
    *) die "unknown argument $1 (usage: publish.sh --version <version> [--ref <ref>] [--remote <url>] [--push])" ;;
  esac
done
printf '%s' "$VERSION" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || die "give --version <major>.<minor>.<patch>"

"$KEEL/product.sh" check >&2 || exit 1
NAME="$(product name)"
TRAILER="$(product public.trailer)"
BRANCH="$(product repository.branches.protected)"
AUTHOR_NAME="$(product public.author.name)"
AUTHOR_EMAIL="$(product public.author.email)"
[ -n "$TRAILER" ] || die "the product file has no public keys (spec/update/README.md)"
[ -n "$AUTHOR_NAME" ] || die "the product file names no public.author for the mirror's commits"
REMOTE="${REMOTE:-$(product public.mirror)}"

origin="$(git -C "$REPO" remote get-url origin 2>/dev/null || true)"
[ "$REMOTE" != "$origin" ] || die "the remote is this repository's own origin ($origin)"
git -C "$REPO" rev-parse --verify --quiet "$REF^{commit}" >/dev/null || die "no commit $REF"

work="$(mktemp -d "${TMPDIR:-/tmp}/keel-publish.XXXXXX")"
# The work folder goes on every exit but one: a commit left unpushed, which the person reads.
keep=0
trap '[ "$keep" = 1 ] || rm -rf "$work"' EXIT
tree="$work/tree"
clone="$work/public"

"$KEEL/public/export.sh" --ref "$REF" "$tree"
"$KEEL/public/check.sh" --secrets "$tree" || die "the tree at $REF may not be published; nothing was committed"

git clone --quiet "$REMOTE" "$clone" || die "cannot clone $REMOTE"
cd "$clone"
git checkout --quiet -B "$BRANCH"
if git rev-parse --verify --quiet "refs/remotes/origin/$BRANCH" >/dev/null; then
  git reset --quiet --hard "origin/$BRANCH"
  foreign="$(git log --format="%H %(trailers:key=$TRAILER,valueonly,separator=%x2C)" "origin/$BRANCH" | awk 'NF < 2 { print $1 }')"
  [ -z "$foreign" ] || die "the mirror's $BRANCH holds commits this script did not make: $foreign"
  published="$(git log --format="%(trailers:key=$TRAILER,valueonly,separator=%x2C)" "origin/$BRANCH" | grep -Fx "$VERSION" || true)"
  [ -z "$published" ] || die "the mirror already holds $NAME $VERSION"
fi

find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
(cd "$tree" && tar -cf - .) | tar -xf -
git add --all
git diff --cached --quiet && die "the tree at $REF is identical to the last one published"

GIT_AUTHOR_NAME="$AUTHOR_NAME" GIT_AUTHOR_EMAIL="$AUTHOR_EMAIL" \
GIT_COMMITTER_NAME="$AUTHOR_NAME" GIT_COMMITTER_EMAIL="$AUTHOR_EMAIL" \
  git commit --quiet --file - <<EOF
$NAME $VERSION

$TRAILER: $VERSION
EOF

if [ "$PUSH" = 1 ]; then
  git push --quiet origin "$BRANCH"
  echo "publish: pushed $NAME $VERSION to $REMOTE"
else
  keep=1
  echo "publish: committed $NAME $VERSION in $clone; nothing was pushed (pass --push)"
fi
