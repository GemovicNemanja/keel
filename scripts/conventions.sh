#!/usr/bin/env bash
# Repository convention checks behind `make conventions`, the git hooks and CI (AGENTS.md §9, §10).
#
#   scripts/conventions.sh                  check every file git tracks or would track (the default)
#   scripts/conventions.sh subject <text>   check a commit subject or pull request title
#   scripts/conventions.sh branch <name>    check a topic branch name
#   scripts/conventions.sh message <file>   check a commit message: its subject, then the whole text
#   scripts/conventions.sh pr               check a pull request described by CI's environment
#
# Each refusal is one line that names the file and the fix. The caps, the plan identifiers, the
# rule-file layout, the scope of the product-name and domain-word checks, the unsafe code that needs
# a SAFETY: comment, the budget rows and the macOS floor have their one home here.
# scripts/conventions-test.sh plants a violation for every check and expects its refusal.
# Requires Perl with JSON::PP, which is in Perl's core.
set -euo pipefail
export LC_ALL=C

cd "$(git rev-parse --show-toplevel)"

EMOJI='[\x{1F000}-\x{1FAFF}\x{2600}-\x{27BF}\x{2B50}\x{2B55}\x{FE0F}]'
# Keel's own ticket IDs (K and a number) live only in PLAN.md and pull request bodies. The ticket,
# spike and decision IDs of the products that consume Keel (M, a number, a dot and a number; S-,
# OD- and UOD- numbers) live nowhere here: not in any file, commit, branch or pull request
# (AGENTS.md non-negotiable 2). SVG path data keeps a space after each command letter so it never
# matches.
KEEL_IDS='\bK[0-9]+(?:\.[0-9]+)?\b|\b[Mm]ilestone [0-9]+\b'
CONSUMER_IDS='\bM[0-9]+\.[0-9]+\b|\bS-[0-9]+\b|\bU?OD-[0-9]+\b'
PLAN_IDS="$KEEL_IDS|$CONSUMER_IDS"
# Fixture manifests follow this schema, and every schema in these folders has schema samples
# (spec/conventions/README.md), which scripts/schema-check.pl runs.
MANIFEST_SCHEMA=spec/conventions/fixtures.schema.json
SAMPLED_SCHEMAS=spec/conventions
# The consumers' product names are never in this public repository, not even hashed. The check reads
# them from a private list outside it: the file KEEL_PRODUCT_NAMES_FILE names, or by default
# ~/.config/keel/product-names, one lowercase name of letters and digits per line, '#' starting a
# comment. CI writes the list from a repository secret. Without the list the check fails on a
# developer's Mac and, with CI set, is skipped and says so, since a pull request from a fork runs
# without secrets (AGENTS.md non-negotiable 2).
PRODUCT_LIST="${KEEL_PRODUCT_NAMES_FILE:-${HOME:-}/.config/keel/product-names}"
if [ -e "$PRODUCT_LIST" ]; then
  PRODUCT_CHECK=on
elif [ -n "${CI:-}" ]; then
  PRODUCT_CHECK=skipped
else
  PRODUCT_CHECK=missing
fi

# Perl shared by every check that looks for a product name. product_name() returns the 1-based
# position of the first name anywhere inside a word, in any case, or undef; product_mask() replaces
# each name with ***. Refusals give the position and mask every name in what they quote (a path, a
# subject, a branch), and list errors give the line number, never the line.
PRODUCT_PERL='
our ($product_re, @product_errors);
sub load_products {
  my ($file) = @_;
  return if $ENV{PRODUCT_CHECK} ne "on";
  my $fh;
  if (!open($fh, "<", $file)) { push @product_errors, "the product-name list $file cannot be read"; return }
  my ($n, @names) = (0);
  while (my $line = <$fh>) {
    $n++;
    $line =~ s/#.*//;
    next if $line =~ /^\s*$/;
    if ($line =~ /^\s*([a-z0-9]+)\s*$/) { push @names, $1 }
    else { push @product_errors, "the product-name list, line $n: write one lowercase name of letters and digits" }
  }
  close $fh;
  if (!@names) { push @product_errors, "the product-name list $file holds no names"; return }
  my $alt = join "|", map { quotemeta } sort { length($b) <=> length($a) } @names;
  $product_re = qr/$alt/i;
}
sub product_name {
  return undef unless defined $product_re;
  return $_[0] =~ $product_re ? $-[0] + 1 : undef;
}
sub product_mask {
  my ($text) = @_;
  $text =~ s/$product_re/***/g if defined $product_re;
  return $text;
}
'

# Said once, after every other check has run.
product_list_report() {
  case "$PRODUCT_CHECK" in
    skipped)
      printf 'conventions: the product-name check was skipped: the private list is unavailable to this CI run, as in a pull request from a fork; the maintainer'\''s CI run covers it\n' >&2
      ;;
    missing)
      printf '%s\n' \
        "conventions: the private product-name list is missing ($PRODUCT_LIST), so the product-name check can't run." \
        "conventions: create it outside the repository, one lowercase product name per line, '#' for comments, readable only by you:" \
        "conventions:   mkdir -p ~/.config/keel && touch ~/.config/keel/product-names && chmod 600 ~/.config/keel/product-names" \
        "conventions: or set KEEL_PRODUCT_NAMES_FILE to the file's path. Without the list, see README.md, Working on Keel." >&2
      return 1
      ;;
  esac
}

# Every refusal goes through err() or Perl's product_mask(), so none prints a product name.
err() {
  local msg="conventions: $*"
  if [ "$PRODUCT_CHECK" = on ]; then
    msg="$(PRODUCT_PERL="$PRODUCT_PERL" PRODUCT_LIST="$PRODUCT_LIST" PRODUCT_CHECK=on perl -CSA -e '
      eval $ENV{PRODUCT_PERL}; die $@ if $@;
      load_products($ENV{PRODUCT_LIST});
      print product_mask($ARGV[0]);' "$msg")" || msg="conventions: a refusal that could not be masked"
  fi
  printf '%s\n' "$msg" >&2
}

# The commit types are read from the table in AGENTS.md §9, their one home.
commit_types() {
  local types
  types="$(sed -n 's/^| `\([a-z]*\)` | .*/\1/p' AGENTS.md 2>/dev/null | paste -sd '|' -)"
  [ -n "$types" ] || { err "AGENTS.md: no commit type table in §9"; exit 1; }
  printf '%s' "$types"
}

# public_text <where> <text> [ids]: refuses a product name in the text, and with "ids" a consumer's
# ticket, spike or decision ID.
public_text() {
  PRODUCT_PERL="$PRODUCT_PERL" PRODUCT_LIST="$PRODUCT_LIST" PRODUCT_CHECK="$PRODUCT_CHECK" CONSUMER_IDS="$CONSUMER_IDS" perl -CSA -e '
    eval $ENV{PRODUCT_PERL}; die $@ if $@;
    my ($where, $text, $ids) = @ARGV;
    my $bad = 0;
    load_products($ENV{PRODUCT_LIST});
    for (@product_errors) { print STDERR "conventions: $_\n"; $bad = 1 }
    my $at = product_name($text);
    if (defined $at) { print STDERR "conventions: " . product_mask($where) . ": a product name at character $at; Keel never names who uses it\n"; $bad = 1 }
    if (($ids // "") eq "ids" && $text =~ /$ENV{CONSUMER_IDS}/) {
      print STDERR "conventions: " . product_mask($where) . ": the consumer identifier \"$&\"; consumer tickets, spikes and decisions are never named here\n";
      $bad = 1;
    }
    exit $bad;' "$1" "$2" "${3-}"
}

perl_match() {
  perl -CSA -e 'my ($flags, $re, $text) = @ARGV; exit((($flags eq "i") ? $text =~ /$re/i : $text =~ /$re/) ? 0 : 1)' "$1" "$2" "$3"
}

# Dependabot capitalises its verb when every conventional commit it samples on main has a capital
# after a colon somewhere in its message, as each co-author trailer gives it, and later copies its
# own last subject; no dependabot.yml setting changes that. Its exact subject, `ci: Bump <action>
# from <version> to <version>` with the prefix dependabot.yml sets, may keep the capital on its own
# branches; every other subject rule still applies.
dependabot_subject() {
  local form='^ci: Bump [A-Za-z0-9._-]+/[A-Za-z0-9._/-]+ from [A-Za-z0-9.+-]+ to [A-Za-z0-9.+-]+$'
  [[ "$1" =~ $form ]]
}

# check_subject <subject> [dependabot]: the second argument marks a subject from a Dependabot branch.
check_subject() {
  local subject="$1" types summary ok=0
  types="$(commit_types)"
  if ! printf '%s' "$subject" | grep -Eq "^($types)(\([a-z0-9][a-z0-9-]*\))?!?: [^ ]"; then
    err "'$subject': write <type>(<optional-scope>): <summary>, with a type from ${types//|/, }"
    return 1
  fi
  summary="${subject#*: }"
  case "$summary" in
    [[:upper:]]*)
      if ! { [ "${2-}" = dependabot ] && dependabot_subject "$subject"; }; then
        err "'$subject': start the summary with a lowercase letter"; ok=1
      fi
      ;;
  esac
  case "$summary" in *.) err "'$subject': drop the trailing period"; ok=1 ;; esac
  perl -CSA -e 'exit(length($ARGV[0]) < 70 ? 0 : 1)' "$subject" \
    || { err "'$subject': keep it under 70 characters"; ok=1; }
  if perl_match "" "$EMOJI" "$subject"; then err "'$subject': remove the emoji"; ok=1; fi
  if perl_match "" "$PLAN_IDS" "$subject"; then err "'$subject': remove plan identifiers"; ok=1; fi
  public_text "'$subject'" "$subject" || ok=1
  return $ok
}

# keel_ids_in <where> <text>: refuses Keel's own ticket IDs, which live only in PLAN.md and pull
# request bodies, never in a commit message.
keel_ids_in() {
  if perl_match "" "$KEEL_IDS" "$2"; then
    err "$1: remove plan identifiers; a Keel ticket ID belongs only in the pull request body"
    return 1
  fi
}

# emoji_in <where> <text>: refuses an emoji anywhere in a commit message, its body included.
emoji_in() {
  if perl_match "" "$EMOJI" "$2"; then
    err "$1: remove the emoji"
    return 1
  fi
}

# A commit message, as the commit-msg hook gets it: comment lines dropped, the subject checked as
# above, and the whole text for emoji, Keel ticket IDs, product names and consumer identifiers.
check_message() {
  local text subject ok=0
  text="$(grep -v '^#' "$1" || true)"
  subject="$(printf '%s\n' "$text" | grep -m 1 -v '^[[:space:]]*$' || true)"
  case "$subject" in
    "Merge "*) ;;
    *) check_subject "$subject" || ok=1 ;;
  esac
  emoji_in "the commit message" "$text" || ok=1
  keel_ids_in "the commit message" "$text" || ok=1
  public_text "the commit message" "$text" ids || ok=1
  return $ok
}

check_branch() {
  local branch="$1" types ok=0
  types="$(commit_types)"
  printf '%s' "$branch" | grep -Eq "^($types)/[a-z0-9]+(-[a-z0-9]+)*$" \
    || { err "'$branch': name topic branches <type>/<short-title>, lowercase and hyphenated"; ok=1; }
  if perl_match i "$PLAN_IDS" "$branch"; then err "'$branch': remove plan identifiers"; ok=1; fi
  public_text "'$branch'" "$branch" || ok=1
  return $ok
}

check_pr() {
  local section subject ok=0
  [ "${BASE_REF:?}" = main ] || { err "pull requests go into main, not ${BASE_REF}"; ok=1; }
  # Dependabot (.github/dependabot.yml) names its own branches and writes its own body, so only its
  # title and commit subjects are checked, its own subject form included.
  local bot=0 author=
  case "${HEAD_REF:?}" in
    dependabot/*) bot=1 author=dependabot ;;
    *) check_branch "$HEAD_REF" || ok=1 ;;
  esac
  check_subject "${PR_TITLE:?}" ${author:+"$author"} || ok=1
  # Matched in the shell, not through a pipeline: `grep -q` with `pipefail` reports a broken pipe
  # as a missing section.
  local body newline=$'\n'
  body="$newline$(printf '%s' "${PR_BODY-}" | tr -d '\r')$newline"
  # The body is public: Keel's own ticket ID belongs in it, a consumer's name or IDs never.
  public_text "the pull request body" "${PR_BODY-}" ids || ok=1
  for section in '## Summary' '## Why' '## Test plan'; do
    [ "$bot" = 0 ] || break
    case "$body" in
      *"$newline$section$newline"*) ;;
      *) err "the pull request body needs a '$section' section"; ok=1 ;;
    esac
  done
  local range subjects
  range="${BASE_SHA:?}..${HEAD_SHA:?}"
  subjects="$(git log --no-merges --format='>%s' "$range")" \
    || { err "git can't list the commits in $range"; ok=1; subjects=; }
  if [ -n "$subjects" ]; then
    while IFS= read -r subject; do
      check_subject "${subject#>}" ${author:+"$author"} || ok=1
    done <<< "$subjects"
  fi
  local messages
  messages="$(git log --format=%B "$range")" || messages=
  emoji_in "a commit message in $range" "$messages" || ok=1
  keel_ids_in "a commit message in $range" "$messages" || ok=1
  public_text "a commit message in $range" "$messages" ids || ok=1
  return $ok
}

check_files() {
  local ok=0 dir name file list
  list="$(mktemp "${TMPDIR:-/tmp}/keel-conventions.XXXXXX")"
  trap 'rm -f "$list"' RETURN
  # Tracked files and the new ones git would add, so a check before the first `git add` sees them.
  git ls-files -z --cached --others --exclude-standard > "$list"

  # The rule files: CLAUDE.md is a symlink to AGENTS.md beside every AGENTS.md, and every package
  # under Sources/ has its own AGENTS.md and a test target (AGENTS.md §3, §6).
  if [ ! -L CLAUDE.md ] || [ "$(readlink CLAUDE.md)" != AGENTS.md ]; then
    err "CLAUDE.md must be a symlink to AGENTS.md"; ok=1
  fi
  [ -f .cursor/rules/000-core.mdc ] || { err "missing the Cursor pointer .cursor/rules/000-core.mdc"; ok=1; }
  for file in docs/agent-guide.md LICENSE NOTICE CHANGELOG.md README.md; do
    [ -f "$file" ] || { err "missing $file (AGENTS.md §3)"; ok=1; }
  done
  for dir in Sources/*/; do
    [ -d "$dir" ] || continue
    name="$(basename "$dir")"
    [ -f "${dir}AGENTS.md" ] || { err "missing ${dir}AGENTS.md (template in docs/agent-guide.md)"; ok=1; }
    [ -d "Tests/${name}Tests" ] || { err "missing Tests/${name}Tests; every package has tests (AGENTS.md §6)"; ok=1; }
  done
  for dir in spec/*/; do
    [ -d "$dir" ] || continue
    [ -f "${dir}README.md" ] || { err "missing ${dir}README.md; every spec area has one"; ok=1; }
  done

  LIST="$list" EMOJI="$EMOJI" KEEL_IDS="$KEEL_IDS" CONSUMER_IDS="$CONSUMER_IDS" PRODUCT_PERL="$PRODUCT_PERL" \
    PRODUCT_LIST="$PRODUCT_LIST" PRODUCT_CHECK="$PRODUCT_CHECK" perl - <<'PERL' || ok=1
use strict;
use warnings;
# The refusals below quote section signs, so the source is read as UTF-8 like the files it checks.
use utf8;
binmode STDERR, ":encoding(UTF-8)";
use JSON::PP ();

my $bad = 0;
sub refuse { my ($where, $why) = @_; print STDERR product_mask("conventions: $where: $why") . "\n"; $bad = 1 }

my $emoji = qr/$ENV{EMOJI}/;
my $keel_ids = qr/$ENV{KEEL_IDS}/;
my $consumer_ids = qr/$ENV{CONSUMER_IDS}/;

# Line caps. A file loaded into every agent session stays short, and so does each of its lines.
my %cap = ("AGENTS.md" => 220, "docs/agent-guide.md" => 150, "PLAN.md" => 1200);
my $package_rules_cap = 150;
my $decision_cap = 200;
my $line_cap = 400;
my $size_cap = 512 * 1024;

# The macOS floor (AGENTS.md §5): Package.swift declares exactly this one.
my $macos_floor = ".macOS(.v15)";

# The unsafe code of AGENTS.md §5: each use carries a // SAFETY: comment.
my $unsafe = qr/\@unchecked\s+Sendable|\bnonisolated\(unsafe\)|\bunowned\(unsafe\)|\b(?:Autoreleasing)?Unsafe(?:Mutable)?(?:Raw)?(?:Buffer)?Pointer\b|\bOpaquePointer\b|\bunsafeBitCast\b/;

sub read_file {
  my ($file) = @_;
  open(my $fh, "<:raw", $file) or return undef;
  local $/;
  my $bytes = <$fh>;
  close $fh;
  return $bytes // "";
}

# The domain-word lists are vendored from the consumers that keep one, a file each under
# scripts/domain-words/, and the check refuses the words of all of them.
my $word_lists = "scripts/domain-words";
sub word_lists {
  my %words;
  my @lists = sort glob("$word_lists/*.txt");
  refuse("$word_lists/", "holds no word list; vendor each consumer's list as a .txt file there") unless @lists;
  for my $file (@lists) {
    my ($n, $count) = (0, 0);
    for my $line (split /\n/, read_file($file) // "") {
      $n++;
      $line =~ s/#.*//;
      next if $line =~ /^\s*$/;
      if ($line =~ /^\s*([a-z0-9]+)\s*$/) { $words{$1} = 1; $count++ }
      else { refuse("$file:$n", "write one lowercase word of letters and digits") }
    }
    refuse($file, "holds no words") unless $count;
  }
  return %words;
}

# Product names (AGENTS.md non-negotiable 2): refused anywhere in a word, in any case, in every line
# of every tracked text file, in the bytes of every other file, in every path and symlink target, so
# an identifier built from one is caught too. No exceptions. A file named like the private list is
# refused too: the list never enters the repository.
eval $ENV{PRODUCT_PERL};
die $@ if $@;
our @product_errors;
load_products($ENV{PRODUCT_LIST});
for (@product_errors) { print STDERR "conventions: $_\n"; $bad = 1 }

# Domain words: refused as whole words and plurals, with reviewed exceptions.
my %deny = word_lists();
my %allow;
my $n = 0;
for my $line (split /\n/, read_file("scripts/domain-words-allow.txt") // "") {
  $n++;
  next if $line =~ /^\s*(?:#|$)/;
  my ($word, $path, $reason) = $line =~ /^(\S+)\s+(\S+)\s+(.*\S)\s*$/;
  if (!defined $reason) { refuse("scripts/domain-words-allow.txt:$n", "write <word> <path> <reason>"); next }
  refuse("scripts/domain-words-allow.txt:$n", "\"$word\" is in no list under $word_lists/; remove the line") unless $deny{lc $word};
  refuse("scripts/domain-words-allow.txt:$n", "$path does not exist; remove the line") unless -e $path;
  $allow{lc $word}{$path} = 1;
}

sub domain_word {
  my ($token) = @_;
  for my $form ($token, ($token =~ /^(.+)ies$/ ? "$1y" : ()), ($token =~ /^(.+?)e?s$/ ? $1 : ()), ($token =~ /^(.+)s$/ ? $1 : ())) {
    return $form if $deny{$form};
  }
  return undef;
}

sub allowed {
  my ($word, $file) = @_;
  for my $path (keys %{ $allow{$word} || {} }) {
    return 1 if $file eq $path || ($path =~ m{/$} && index($file, $path) == 0);
  }
  return 0;
}

sub check_product {
  my ($where, $text) = @_;
  my $at = product_name($text);
  refuse($where, "a product name at character $at; Keel names what code does, never who uses it") if defined $at;
}

sub check_domain {
  my ($file, $n, $text) = @_;
  while ($text =~ /([A-Za-z][A-Za-z0-9]*)/g) {
    my $run = $1;
    $run =~ s/([a-z0-9])([A-Z])/$1 $2/g;
    $run =~ s/([A-Z]+)([A-Z][a-z])/$1 $2/g;
    for my $token (split / /, lc $run) {
      my $word = domain_word($token) or next;
      next if allowed($word, $file);
      refuse("$file:$n", "the domain word \"$token\"; build a generic building block (scripts/domain-words-allow.txt for a reviewed exception)");
    }
  }
}

# Single-home facts: each pattern may appear only in its home file.
my @single;
$n = 0;
for my $line (split /\n/, read_file("scripts/single-home.tsv") // "") {
  $n++;
  next if $line =~ /^\s*(?:#|$)/;
  my ($pattern, $home) = split /\t+/, $line;
  if (!defined $home) { refuse("scripts/single-home.tsv:$n", "write <pattern><tab><home>"); next }
  push @single, [qr/$pattern/, $home, $pattern];
}

open(my $lf, "<:raw", $ENV{LIST}) or die "conventions: cannot read the file list\n";
my @files = do { local $/ = "\0"; map { chomp; $_ } <$lf> };
close $lf;

# Paths that differ only in case collide on the case-insensitive file system of a Mac.
my %seen_case;
for my $file (@files) {
  my @parts = split m{/}, $file;
  for my $i (0 .. $#parts) {
    my $path = join "/", @parts[0 .. $i];
    my $key = lc $path;
    if (exists $seen_case{$key} && $seen_case{$key} ne $path) {
      refuse($path, "differs only in case from $seen_case{$key}");
    }
    $seen_case{$key} //= $path;
  }
}

if (-f "Package.swift") {
  my $manifest = read_file("Package.swift") // "";
  my @floors = $manifest =~ /\.macOS\(\s*[^)]*\)/g;
  refuse("Package.swift", "declare the macOS floor $macos_floor (AGENTS.md §5)") unless grep { $_ eq $macos_floor } @floors;
  refuse("Package.swift", "\"$_\" is not the macOS floor $macos_floor; guard newer APIs with availability instead") for grep { $_ ne $macos_floor } @floors;
}

# Size budgets (PLAN.md §5.2): scripts/budgets.tsv has one row for each product of PLAN.md §2.1 and
# nothing else, so every package under Sources/ has one. `make size` measures against them.
{
  my $budgets = "scripts/budgets.tsv";
  my %planned;
  my $section = "";
  for my $line (split /\n/, read_file("PLAN.md") // "") {
    $section = $1 if $line =~ /^###\s+([0-9.]+)\s/;
    $planned{$1} = 1 if $section eq "2.1" && $line =~ /^\|\s*`(Keel[A-Za-z0-9]*)`\s*\|/;
  }
  refuse("PLAN.md", "§2.1 lists no product; the budget check reads its table") unless %planned;
  my (%budgeted, $n);
  for my $line (split /\n/, read_file($budgets) // "") {
    $n++;
    next if $line =~ /^\s*(?:#|$)/;
    my ($product, $lines) = $line =~ /^(\S+)\t+([1-9][0-9]*)\s*$/;
    if (!defined $lines) { refuse("$budgets:$n", "write <product><tab><source lines>"); next }
    refuse("$budgets:$n", "$product has a second row") if $budgeted{$product}++;
    refuse("$budgets:$n", "$product is not a product of PLAN.md §2.1; remove the row") unless $planned{$product};
  }
  refuse($budgets, "no row for $_, a product of PLAN.md §2.1") for grep { !$budgeted{$_} } sort keys %planned;
  for my $dir (sort glob("Sources/*")) {
    next unless -d $dir;
    (my $product = $dir) =~ s{^Sources/}{};
    refuse($dir, "has no row in $budgets; packages are the products of PLAN.md §2.1") unless $budgeted{$product};
  }
}

my (%decision_files, %index_links);
for my $file (@files) {
  check_product($file, $file);
  refuse($file, "a product-name list; the list lives outside the repository (KEEL_PRODUCT_NAMES_FILE)") if $file =~ m{(?:^|/)product-names(?:\.[^/]*)?$};
  if (-l $file) { check_product("$file (its link target)", readlink($file) // ""); next }
  next if !-f $file;
  my $fixture = $file =~ m{(?:^|/)fixtures/};
  my $stored_fixture = $file =~ m{(?:^|/)fixtures/files/};
  refuse($file, "larger than 512 KB; keep large inputs generated, not stored") if -s $file > $size_cap;
  $decision_files{$1} = $file if $file =~ m{^spec/decisions/([0-9]{4})-[a-z0-9-]+\.md$};
  my $bytes = read_file($file);
  next unless defined $bytes;
  # A binary or non-UTF-8 file skips the text checks, but not the product names, which are ASCII: its
  # bytes are searched as they are and with NULs dropped, so UTF-16 text is caught too.
  my $text = $bytes;
  if (index($bytes, "\0") >= 0 || !utf8::decode($text)) {
    (my $squeezed = $bytes) =~ tr/\0//d;
    my $at = product_name($bytes) // product_name($squeezed);
    refuse($file, "a product name in a binary or non-UTF-8 file, near byte $at; Keel names what code does, never who uses it") if defined $at;
    next;
  }

  if ($file =~ /\.json$/ && !$stored_fixture) {
    eval { JSON::PP->new->decode($text); 1 } or refuse($file, "not valid JSON");
  }

  my @lines = split /\n/, $text, -1;
  pop @lines if @lines && $lines[-1] eq "";
  my $count = scalar @lines;
  my $package_rules = $file =~ m{^Sources/[^/]+/AGENTS\.md$};
  my $capped_lines = $file eq "AGENTS.md" || $package_rules || $file eq "docs/agent-guide.md";
  my $cap = $cap{$file} // ($package_rules ? $package_rules_cap : undef)
    // ($file =~ m{^spec/decisions/[0-9]{4}-} ? $decision_cap : undef);
  refuse($file, "$count lines, over its cap of $cap; shorten it or point at the spec") if defined $cap && $count > $cap;

  my $swift = $file =~ /\.swift$/;
  my $test_source = $swift && $file =~ m{(?:^|/)Tests/};
  # Product names are checked in every line of every file. Domain words are checked in code and
  # contracts: every text file of the packages, their tests, the tooling consumers vendor, spec/
  # (fixtures included) and the manifest, whole, except Markdown, where only table rows are checked,
  # since prose may give an invented example.
  my $markdown = $file =~ /\.md$/;
  my $domain_scope = $file =~ m{^(?:Sources|Tests|tooling|spec)/} || $file eq "Package.swift";
  my $fenced = 0;
  # The comment lines directly above the current Swift line, where its SAFETY: comment must be.
  my @comments_above;

  for my $i (0 .. $#lines) {
    my $line = $lines[$i];
    my $ln = $i + 1;
    my $where = "$file:$ln";
    refuse($where, "a merge conflict marker") if $line =~ /^(?:<{7}|>{7}) /;
    refuse($where, "remove the emoji") if $line =~ $emoji;
    refuse($where, "remove the plan identifier \"$&\"; Keel ticket IDs live only in PLAN.md and pull request bodies") if $file ne "PLAN.md" && $line =~ $keel_ids;
    refuse($where, "the consumer identifier \"$&\"; consumer tickets, spikes and decisions are never named here") if $line =~ $consumer_ids;
    refuse($where, "an absolute home path; use a path relative to the repository or the home folder") if $line =~ m{/Users/[A-Za-z0-9._-]+};
    if (!$fixture) {
      refuse($where, "a carriage return; use LF line endings") if $line =~ /\r/;
      refuse($where, "trailing whitespace") if $line =~ /[ \t]+\r?$/;
    }
    $fenced = !$fenced if $markdown && $line =~ /^\s*(?:```|~~~)/;
    if ($capped_lines && !$fenced && $line !~ /^\s*\|/ && length($line) > $line_cap) {
      refuse($where, length($line) . " characters, over the line cap of $line_cap; split it");
    }
    if ($markdown && !$fenced) {
      (my $plain = $line) =~ s/`[^`]*`//g;
      while ($plain =~ /\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g) {
        my $target = $1;
        next if $target =~ m{^(?:[a-z][a-z0-9+.-]*:|#|<)}i;
        $target =~ s/[#?].*$//;
        next if $target eq "";
        (my $base = $file) =~ s{/?[^/]+$}{};
        my $path = $target =~ m{^/} ? substr($target, 1) : ($base eq "" ? $target : "$base/$target");
        1 while $path =~ s{(?:^|/)\./}{/} || $path =~ s{[^/]+/\.\./}{} ;
        $path =~ s{^/}{};
        refuse($where, "links to $target, which does not exist") unless -e $path;
      }
      $index_links{$1} = $where while $file eq "spec/decisions/README.md" && $line =~ /\]\(([0-9]{4})-[a-z0-9-]+\.md\)/g;
    }
    for my $s (@single) {
      my ($re, $home, $pattern) = @$s;
      next if $file eq $home || $file eq "scripts/single-home.tsv";
      refuse($where, "states a fact whose one home is $home ($pattern); point at it instead") if $line =~ $re;
    }
    check_product($where, $line);
    check_domain($file, $ln, $line) if $domain_scope && (!$markdown || $line =~ /^\s*\|/);
    if ($swift) {
      if ($test_source && $line =~ m{~/|/Users/|\bNSHomeDirectory\b|\bhomeDirectoryForCurrentUser\b}) {
        refuse($where, "a home folder in a test; tests use a disposable folder under the temporary directory");
      }
      (my $code = $line) =~ s{//.*$}{};
      if (!$test_source && $code =~ /\b(?:fatalError|preconditionFailure)\(/) {
        refuse($where, "\"$&\" outside tests; return a typed error");
      }
      # Unsafe code needs its SAFETY: comment in tests too: a test's data race is still a race.
      if ($code =~ /($unsafe)/) {
        my $hit = $1;
        refuse($where, "\"$hit\" needs a // SAFETY: comment on the line above stating the invariant")
          unless grep { m{^\s*//\s*SAFETY:\s*\S} } @comments_above;
      }
      if ($line =~ m{^\s*//}) { push @comments_above, $line } else { @comments_above = () }
    }
  }
  # A test that sets the quarantine attribute on an app bundle puts Gatekeeper's "is damaged" dialog
  # on the owner's screen (AGENTS.md §6). Refused when one file under Tests/ holds both, anywhere.
  if ($file =~ m{(?:^|/)Tests/}) {
    my ($quarantine) = grep { $lines[$_] =~ /com\.apple\.quarantine/ } 0 .. $#lines;
    my ($app) = grep { $lines[$_] =~ /\.app\b|PathExtension\(\s*"app"/ } 0 .. $#lines;
    if (defined $quarantine && defined $app) {
      refuse("$file:" . ($quarantine + 1), "com.apple.quarantine with an app bundle at line " . ($app + 1)
        . "; name the scratch bundle without .app, since macOS reports a quarantined app as damaged on screen");
    }
  }
}

for my $num (sort keys %decision_files) {
  refuse($decision_files{$num}, "has no row in the spec/decisions/README.md index") unless $index_links{$num};
}
for my $num (sort keys %index_links) {
  refuse($index_links{$num}, "the index names record $num, which has no file") unless $decision_files{$num};
}

# Every rules file has a CLAUDE.md symlink beside it, and no CLAUDE.md stands alone.
for my $file (@files) {
  if ($file =~ m{^(.*/)?AGENTS\.md$}) {
    my $claude = ($1 // "") . "CLAUDE.md";
    refuse($claude, "must be a symlink to AGENTS.md") unless -l $claude && readlink($claude) eq "AGENTS.md";
  }
  if ($file =~ m{(?:^|/)CLAUDE\.md$}) {
    refuse($file, "must be a symlink to AGENTS.md, with the rules in AGENTS.md") unless -l $file && readlink($file) eq "AGENTS.md";
  }
  # Each fixture manifest is named in its area's README, so a contract change shows what it moves.
  if ($file =~ m{^spec/([^/]+)/fixtures/([^/]+\.json)$}) {
    my ($area, $name) = ($1, $2);
    my $readmes = (read_file("spec/$area/README.md") // "") . (read_file("spec/$area/fixtures/README.md") // "");
    refuse($file, "is not listed in spec/$area/README.md") unless index($readmes, $name) >= 0;
  }
}

exit $bad;
PERL

  # Schema samples (spec/conventions/README.md): every fixture manifest in spec/ that names a schema
  # is run against it, and every schema in the sampled folders has a valid and an invalid sample.
  local manifests=() out line
  while IFS= read -r -d '' file; do
    [[ "$file" =~ ^spec/[^/]+/fixtures/[^/]+\.json$ ]] && [ -f "$file" ] && manifests+=("$file")
  done < "$list"
  if ! out="$(scripts/schema-check.pl samples --manifest-schema "$MANIFEST_SCHEMA" \
    $(printf -- '--cover %s ' $SAMPLED_SCHEMAS) ${manifests[@]+"${manifests[@]}"} 2>&1)"; then
    while IFS= read -r line; do err "$line"; done <<< "$out"
    ok=1
  fi

  # Data files (spec/README.md, schemas first): a JSON file in spec/ outside fixtures/ whose first
  # member is a relative "$schema" validates against that schema, such as a crash-point registry.
  local schema
  while IFS= read -r -d '' file; do
    [[ "$file" =~ ^spec/.*\.json$ && ! "$file" =~ /fixtures/ && ! "$file" =~ \.schema\.json$ ]] || continue
    [ -f "$file" ] || continue
    schema="$(perl -0ne 'print $1 if /\A\s*\{\s*"\$schema"\s*:\s*"([^"]+)"/' "$file")"
    [[ -n "$schema" && ! "$schema" =~ :// ]] || continue
    if ! out="$(scripts/schema-check.pl instance "$(dirname "$file")/$schema" "$file" 2>&1)"; then
      while IFS= read -r line; do err "$line"; done <<< "$out"
      ok=1
    fi
  done < "$list"
  return $ok
}

status=0
case "${1:-files}" in
  files) check_files || status=1 ;;
  subject) check_subject "${2:?usage: conventions.sh subject <text>}" || status=1 ;;
  message) check_message "${2:?usage: conventions.sh message <file>}" || status=1 ;;
  branch) check_branch "${2:?usage: conventions.sh branch <name>}" || status=1 ;;
  pr) check_pr || status=1 ;;
  *) err "unknown check '$1'"; exit 2 ;;
esac
product_list_report || status=1
exit "$status"
