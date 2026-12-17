#!/usr/bin/env bash
# Reads the product file, the one <name>.keel.json at the repository root (spec/update/README.md).
#
#   product.sh check            refuses a missing, second or malformed product file
#   product.sh get <key>        prints a dotted key's value, each item of a list on its own line, with
#                               the defaults the schema describes; prints nothing for an absent key
#
# The root is the git work tree around the current folder, or KEEL_ROOT when set.
set -euo pipefail
export LC_ALL=C

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/lib" && pwd)"
ROOT="${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"

usage() { echo "usage: product.sh check | product.sh get <key>" >&2; exit 2; }

case "${1:-}" in
  check) [ $# -eq 1 ] || usage ;;
  get) [ $# -eq 2 ] || usage ;;
  *) usage ;;
esac

ROOT="$ROOT" perl -I"$LIB" -MKeelTooling -e '
  my ($mode, $key) = @ARGV;
  my $data = eval { KeelTooling::product($ENV{ROOT}) };
  if (!$data) { print STDERR $@; exit 1 }
  exit 0 if $mode eq "check";
  my $value = KeelTooling::value($data, $key);
  exit 0 unless defined $value;
  if (ref $value eq "ARRAY") { print "$_\n" for @$value }
  elsif (ref $value) { print STDERR "product: $key is not a value; name one of its keys\n"; exit 1 }
  else { print "$value\n" }
' "$@"
