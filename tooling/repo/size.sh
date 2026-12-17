#!/usr/bin/env bash
# Measures each row of a budgets file: the lines of its source and test files that are neither blank
# nor comments. With a ref (`size.sh <budgets> origin/main`) it also prints the growth since that
# commit, for a pull request's Size section. It reports a row over budget, and with --strict fails.
#
#   size.sh [--strict] <budgets> [<ref>]
#
# The budgets file holds one tab-separated row per measured part, "#" starting a comment:
#
#   <name> <source budget> <tests budget, or -> <source patterns> <test patterns, or ->
#
# Patterns are path patterns as the rule file writes them (tooling/README.md), separated by spaces,
# with "!" before the ones to leave out. A line that starts a comment is not counted: "//", "/*" and
# "*" in C-like sources (.swift, .rs, .c, .h, .m, .js, .ts), "#" in scripts and configuration (.sh,
# .pl, .pm, .py, .rb, .toml, .yml, .yaml); elsewhere only blank lines are left out.
set -euo pipefail
export LC_ALL=C

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)"
cd "${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"

STRICT=0
if [ "${1:-}" = --strict ]; then STRICT=1; shift; fi
[ $# -ge 1 ] && [ $# -le 2 ] || { echo "usage: size.sh [--strict] <budgets> [<ref>]" >&2; exit 2; }
BUDGETS="$1"
REF="${2:-}"
[ -f "$BUDGETS" ] || { echo "size: no budgets file $BUDGETS" >&2; exit 1; }
if [ -n "$REF" ]; then
  git rev-parse --verify --quiet "$REF^{commit}" >/dev/null || { echo "size: no commit $REF" >&2; exit 1; }
fi

BUDGETS="$BUDGETS" REF="$REF" STRICT="$STRICT" perl -I"$LIB" -MKeelTooling - <<'PERL'
use strict;
use warnings;

my ($ref, $budgets) = ($ENV{REF}, $ENV{BUDGETS});

# The files git tracks or would track, or the files of a commit.
sub files_at {
  my ($at) = @_;
  my @cmd = $at eq "" ? ("git", "ls-files", "-z", "--cached", "--others", "--exclude-standard")
                      : ("git", "ls-tree", "-r", "-z", "--name-only", $at);
  open(my $fh, "-|", @cmd) or die "size: cannot list files\n";
  local $/ = "\0";
  my @files = map { chomp; $_ } <$fh>;
  close $fh;
  return @files;
}

sub content {
  my ($at, $file) = @_;
  return -l $file || !-f $file ? undef : KeelTooling::read_bytes($file) if $at eq "";
  open(my $fh, "-|", "git", "show", "$at:$file") or return undef;
  local $/;
  my $text = <$fh>;
  close $fh;
  return $text // "";
}

sub count {
  my ($file, $text) = @_;
  my $comment = $file =~ /\.(?:swift|rs|c|h|m|js|ts)$/ ? qr{^\s*(?://|/\*|\*)}
              : $file =~ /\.(?:sh|pl|pm|py|rb|toml|ya?ml)$/ ? qr{^\s*#}
              : qr{(?!)};
  return scalar grep { !/^\s*$/ && !/$comment/ } split /\n/, $text;
}

sub measure {
  my ($at, $files, $select) = @_;
  my $n = 0;
  for my $file (grep { $select->($_) } @$files) { $n += count($file, content($at, $file) // "") }
  return $n;
}

open(my $fh, "<", $budgets) or die "size: cannot read $budgets\n";
my (@rows, $n);
while (my $line = <$fh>) {
  $n++;
  chomp $line;
  next if $line =~ /^\s*(?:#|$)/;
  my ($name, $source_budget, $tests_budget, $sources, $tests) = split /\t+/, $line;
  die "size: $budgets:$n: write <name> <source budget> <tests budget or -> <source patterns> <test patterns or ->, separated by tabs\n"
    unless defined $tests && $source_budget =~ /^[0-9]+$/ && $tests_budget =~ /^(?:[0-9]+|-)$/;
  my $none = sub { 0 };
  push @rows, [$name, $source_budget, $tests_budget, KeelTooling::selector(split " ", $sources),
    $tests eq "-" ? $none : KeelTooling::selector(split " ", $tests)];
}
close $fh;

my @now = files_at("");
my @then = $ref ne "" ? files_at($ref) : ();
my @over;
printf "%-24s %14s %14s%s\n", "part", "source/budget", "tests/budget", $ref ne "" ? "  growth since $ref" : "";
for my $row (@rows) {
  my ($name, $source_budget, $tests_budget, $sources, $tests) = @$row;
  my ($source, $test) = (measure("", \@now, $sources), measure("", \@now, $tests));
  my $growth = "";
  if ($ref ne "") {
    $growth = sprintf "  %+d / %+d", $source - measure($ref, \@then, $sources), $test - measure($ref, \@then, $tests);
  }
  my $over = $source > $source_budget || ($tests_budget ne "-" && $test > $tests_budget);
  push @over, $name if $over;
  printf "%-24s %14s %14s%s%s\n", $name, "$source/$source_budget", "$test/$tests_budget", $growth, $over ? "  over budget" : "";
}
if (@over && $ENV{STRICT}) {
  print STDERR "size: $_ is over its budget; shrink it, or raise its row in $budgets and say why in the pull request\n" for @over;
  exit 1;
}
PERL
