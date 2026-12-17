#!/usr/bin/env bash
# Runs one gh command as the owner, whatever account this Mac's gh has active (AGENTS.md §12).
# It takes the owner's token for this command only, refuses when GitHub reports another login, and
# never switches the global account or prints the token.
#
#   scripts/gh.sh <gh arguments...>
set -euo pipefail

OWNER=GemovicNemanja
die() { echo "gh.sh: $*" >&2; exit 1; }

[ $# -ge 1 ] || die "usage: gh.sh <gh arguments...>"
token="$(gh auth token --hostname github.com --user "$OWNER" 2>/dev/null)" \
  || die "no gh token for $OWNER on this Mac; ask the owner to sign in with gh auth login"
login="$(env -u GITHUB_TOKEN GH_TOKEN="$token" gh api user --jq .login)" \
  || die "GitHub did not answer who the token belongs to"
[ "$login" = "$OWNER" ] || die "the token acts as $login, not $OWNER"
exec env -u GITHUB_TOKEN GH_TOKEN="$token" gh "$@"
