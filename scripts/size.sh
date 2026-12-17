#!/usr/bin/env bash
# Measures each product against scripts/budgets.tsv (PLAN.md §5.2), behind `make size`: the Swift
# lines under Sources/<Product>/ and Tests/<Product>Tests/ that are neither blank nor comments.
# Tests are reported without a budget. With a ref (`make size DIFF=origin/main`) it also prints the
# growth since that commit, for a pull request's Size section. It fails when a product's source
# passes its budget.
#
#   scripts/size.sh [<ref>]
set -euo pipefail
export LC_ALL=C
cd "$(git rev-parse --show-toplevel)"

REF="${1:-}"
if [ -n "$REF" ]; then
  git rev-parse --verify --quiet "$REF^{commit}" >/dev/null || { echo "size: no commit $REF" >&2; exit 1; }
fi

REF="$REF" perl - <<'PERL'
use strict;
use warnings;

my $ref = $ENV{REF};

# The files git tracks or would track, or the files of a commit.
sub files_at {
  my ($at) = @_;
  my @cmd = $at eq "" ? ("git", "ls-files", "-z", "--cached", "--others", "--exclude-standard")
                      : ("git", "ls-tree", "-r", "-z", "--name-only", $at);
  open(my $fh, "-|", @cmd) or die "size: cannot list files\n";
  local $/ = "\0";
  my @files = map { chomp; $_ } <$fh>;
  close $fh;
  return grep { /\.swift$/ } @files;
}

sub content {
  my ($at, $file) = @_;
  my $fh;
  if ($at eq "") {
    return undef if -l $file || !-f $file;
    open($fh, "<", $file) or return undef;
  } else {
    open($fh, "-|", "git", "show", "$at:$file") or return undef;
  }
  local $/;
  my $text = <$fh>;
  close $fh;
  return $text // "";
}

# A line that is blank or starts a comment (//, /*, *) is not counted.
sub count {
  my ($text) = @_;
  return scalar grep { !/^\s*$/ && !m{^\s*(?://|/\*|\*)} } split /\n/, $text;
}

sub measure {
  my ($at, $product) = @_;
  my ($source, $tests) = (0, 0);
  for my $file (files_at($at)) {
    if (index($file, "Sources/$product/") == 0) { $source += count(content($at, $file) // "") }
    elsif (index($file, "Tests/${product}Tests/") == 0) { $tests += count(content($at, $file) // "") }
  }
  return ($source, $tests);
}

open(my $budgets, "<", "scripts/budgets.tsv") or die "size: cannot read scripts/budgets.tsv\n";
my @over;
printf "%-18s %14s %6s%s\n", "product", "source/budget", "tests", $ref ne "" ? "  growth since $ref" : "";
while (my $line = <$budgets>) {
  next if $line =~ /^\s*(?:#|$)/;
  my ($product, $budget) = split " ", $line;
  my ($source, $tests) = measure("", $product);
  my $growth = "";
  if ($ref ne "") {
    my ($was_source, $was_tests) = measure($ref, $product);
    $growth = sprintf "  %+d / %+d", $source - $was_source, $tests - $was_tests;
  }
  my $over = $source > $budget ? "  over budget" : "";
  push @over, "$product has $source source lines, over its budget of $budget" if $over;
  printf "%-18s %14s %6d%s%s\n", $product, "$source/$budget", $tests, $growth, $over;
}
close $budgets;
for (@over) { print STDERR "size: $_; shrink it, or raise its row in scripts/budgets.tsv and say why in the pull request's Size section\n" }
exit(@over ? 1 : 0);
PERL
