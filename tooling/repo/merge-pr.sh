#!/usr/bin/env bash
# Merges one pull request, only when it is safe, then deletes its topic branch. Without branch
# protection, this script is what makes every check required.
#
#   merge-pr.sh <number>                 an ungated pull request
#   merge-pr.sh --signed-off <number>    a needs-signoff pull request, only after the owner approved it
#
# It refuses unless: the repository's own git config (--local) names user.email; the GitHub login is
# the product file's repository.account (gh.sh); the pull request is open, not a draft, and follows
# the branch flow of repository.branches (into the protected branch, or into the integration branch,
# which alone goes into the protected one); at least one check ran and every check passed or was
# skipped; GitHub reports the branch mergeable; and a needs-signoff label is matched by
# --signed-off. It merges with a merge commit pinned to the head it checked, so a push after the
# check makes the merge fail, and authored with that local user.email, so the merge commit carries
# the identity every other commit here does rather than the address GitHub would pick for the
# account. It deletes the topic branch only when the base holds every commit of it, and never
# deletes the protected or integration branch.
set -euo pipefail
export LC_ALL=C

KEEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
die() { echo "merge-pr: $*" >&2; exit 1; }

signed_off=0
if [ "${1:-}" = --signed-off ]; then signed_off=1; shift; fi
[ $# -eq 1 ] && [[ "$1" =~ ^[0-9]+$ ]] || die "usage: merge-pr.sh [--signed-off] <number>"
number="$1"

cd "$(git rev-parse --show-toplevel)"
author_email="$(git config --local user.email || true)"
[ -n "$author_email" ] || die "git config --local user.email is unset here; set this repository's own address, never a global one"
protected="$("$KEEL/product.sh" get repository.branches.protected)" || exit 1
integration="$("$KEEL/product.sh" get repository.branches.integration)"
gh_owner() { "$KEEL/repo/gh.sh" "$@"; }

IFS=$'\t' read -r state draft base head oid merge_state labels < <(
  gh_owner pr view "$number" --json state,isDraft,baseRefName,headRefName,headRefOid,mergeStateStatus,labels \
    --jq '[.state, .isDraft, .baseRefName, .headRefName, .headRefOid, .mergeStateStatus, ([.labels[].name] | join(","))] | @tsv'
)
[ "$state" = OPEN ] || die "pull request #$number is $state"
[ "$draft" = false ] || die "pull request #$number is a draft"
if [ -n "$integration" ]; then
  case "$base" in
    "$integration") [ "$head" != "$protected" ] || die "pull request #$number merges $protected into $integration" ;;
    "$protected") [ "$head" = "$integration" ] || die "pull request #$number targets $protected; only $integration goes there" ;;
    *) die "pull request #$number targets $base, not $integration or $protected" ;;
  esac
else
  [ "$base" = "$protected" ] || die "pull request #$number targets $base, not $protected"
fi
case ",$labels," in
  *,needs-signoff,*) [ "$signed_off" = 1 ] || die "pull request #$number needs the owner's sign-off" ;;
esac
case "$merge_state" in
  CLEAN | HAS_HOOKS | UNSTABLE | BEHIND) ;;
  *) die "pull request #$number is not mergeable ($merge_state); merge $base into it and wait for its checks" ;;
esac

# Every check must have passed or been skipped, and at least one must have passed.
checks="$(gh_owner pr checks "$number" --json name,bucket --jq '.[] | "\(.bucket)\t\(.name)"' || true)"
[ -n "$checks" ] || die "pull request #$number has no checks"
passed=0
while IFS=$'\t' read -r bucket name; do
  case "$bucket" in
    pass) passed=1 ;;
    skipping) ;;
    *) die "check '$name' is $bucket" ;;
  esac
done <<< "$checks"
[ "$passed" = 1 ] || die "no check of pull request #$number passed"

gh_owner pr merge "$number" --merge --match-head-commit "$oid" --author-email "$author_email"
echo "merge-pr: merged #$number ($head at $oid)"

# The protected and integration branches stay; a topic branch goes only when the base holds all of
# it, since a commit pushed after the check would be lost.
if [ "$head" = "$protected" ] || [ "$head" = "$integration" ]; then exit 0; fi
git fetch --quiet origin "$base" "$head" || die "merged; cannot fetch origin/$head to check it before deleting it"
left="$(git rev-list --count "origin/$base..origin/$head")"
[ "$left" = 0 ] || die "merged; origin/$head holds $left commits $base lacks, so it stays; report them"
git push --quiet origin --delete "$head"
echo "merge-pr: deleted origin/$head"
