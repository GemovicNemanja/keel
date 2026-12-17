#!/usr/bin/env bash
# Runs one gh command as the product file's repository.account, whatever account gh has active on
# this machine. It takes that account's token for this command only, refuses when GitHub reports
# another login, and never switches the global account or prints the token.
#
#   gh.sh <gh arguments...>
set -euo pipefail

KEEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
die() { echo "gh.sh: $*" >&2; exit 1; }

[ $# -ge 1 ] || die "usage: gh.sh <gh arguments...>"
OWNER="$("$KEEL/product.sh" get repository.account)" || exit 1
token="$(gh auth token --hostname github.com --user "$OWNER" 2>/dev/null)" \
  || die "no gh token for $OWNER on this machine; sign in with gh auth login"
login="$(env -u GITHUB_TOKEN GH_TOKEN="$token" gh api user --jq .login)" \
  || die "GitHub did not answer who the token belongs to"
[ "$login" = "$OWNER" ] || die "the token acts as $login, not $OWNER"
exec env -u GITHUB_TOKEN GH_TOKEN="$token" gh "$@"
