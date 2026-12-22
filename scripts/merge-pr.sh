#!/usr/bin/env bash
# Merges one pull request into main, only when it is safe, then deletes its topic branch
# (AGENTS.md §9). Every check is required whether or not branch protection is configured, and this
# script is what enforces it.
#
#   scripts/merge-pr.sh <number>                 an ungated pull request
#   scripts/merge-pr.sh --signed-off <number>    a needs-signoff pull request, only after the owner
#                                                approved it explicitly in the session (AGENTS.md §7)
#
# It refuses unless: the repository's own git config (--local) names user.email; the GitHub login is
# the owner's; the pull request is open, not a draft, and targets main; at least one check ran and
# every check passed or was skipped; GitHub reports the branch mergeable; and a needs-signoff label
# is matched by --signed-off. It merges with a merge commit pinned to the head it checked, so a push
# after the check makes the merge fail, and authored with that local user.email, the owner's
# identity every other commit here carries (AGENTS.md §12), rather than the address GitHub would
# pick for the account. It deletes the topic branch only when origin/main holds every commit of it.
set -euo pipefail
export LC_ALL=C

die() { echo "merge-pr: $*" >&2; exit 1; }

signed_off=0
if [ "${1:-}" = --signed-off ]; then signed_off=1; shift; fi
[ $# -eq 1 ] && [[ "$1" =~ ^[0-9]+$ ]] || die "usage: merge-pr.sh [--signed-off] <number>"
number="$1"

cd "$(git rev-parse --show-toplevel)"
author_email="$(git config --local user.email || true)"
[ -n "$author_email" ] || die "git config --local user.email is unset here; set the owner's personal address in this repository (AGENTS.md §12)"
# scripts/gh.sh refuses unless GitHub reports the owner's login.
gh_owner() { scripts/gh.sh "$@"; }

IFS=$'\t' read -r state draft base head oid merge_state labels < <(
  gh_owner pr view "$number" --json state,isDraft,baseRefName,headRefName,headRefOid,mergeStateStatus,labels \
    --jq '[.state, .isDraft, .baseRefName, .headRefName, .headRefOid, .mergeStateStatus, ([.labels[].name] | join(","))] | @tsv'
)
[ "$state" = OPEN ] || die "pull request #$number is $state"
[ "$draft" = false ] || die "pull request #$number is a draft"
[ "$base" = main ] || die "pull request #$number targets $base, not main"
case ",$labels," in
  *,needs-signoff,*) [ "$signed_off" = 1 ] || die "pull request #$number needs the owner's sign-off (AGENTS.md §7)" ;;
esac
case "$merge_state" in
  CLEAN | HAS_HOOKS | UNSTABLE | BEHIND) ;;
  *) die "pull request #$number is not mergeable ($merge_state); merge origin/main into it and wait for its checks" ;;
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

# The branch goes only when main holds all of it: a commit pushed after the check would be lost.
git fetch --quiet origin main "$head" || die "merged; cannot fetch origin/$head to check it before deleting it"
left="$(git rev-list --count "origin/main..origin/$head")"
[ "$left" = 0 ] || die "merged; origin/$head holds $left commits main lacks, so it stays; report them"
git push --quiet origin --delete "$head"
echo "merge-pr: deleted origin/$head"
