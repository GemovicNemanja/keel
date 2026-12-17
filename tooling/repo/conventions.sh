#!/usr/bin/env bash
# The conventions runner: the checks behind a repository's `make conventions`, its git hooks and its
# pull request job, driven by the rule file the product file names (repository.rules).
#
#   conventions.sh                  check every file git tracks or would track (the default)
#   conventions.sh subject <text>   check a commit subject or pull request title
#   conventions.sh branch <name>    check a topic branch name
#   conventions.sh message <file>   check a commit message: its subject, then the whole text
#   conventions.sh pr               check a pull request described by CI's environment (PR_TITLE,
#                                   PR_BODY, HEAD_REF, BASE_REF, BASE_SHA, HEAD_SHA)
#
# The rule file's verbs are in tooling/README.md. The branch flow comes from the product file: a pull
# request goes into the protected branch, or, with an integration branch, into the integration
# branch, which alone goes into the protected one. When this script is a vendored copy, the files
# check also refuses a vendored file whose hash differs from the copy's SHA256SUMS. Each refusal is
# one line that names the file and the fix.
set -euo pipefail
export LC_ALL=C

KEEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ROOT="${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"
cd "$ROOT"
export KEEL_ROOT="$ROOT"

EMOJI='[\x{1F000}-\x{1FAFF}\x{2600}-\x{27BF}\x{2B50}\x{2B55}\x{FE0F}]'

err() { printf 'conventions: %s\n' "$*" >&2; }

# The values every check needs, read once: the rule file the product file names, the branch flow,
# the plan identifier pattern and the commit types of the rule file's last ids, types and types-table
# lines (each NUL-terminated, in that order).
values="$(mktemp "${TMPDIR:-/tmp}/keel-conventions-values.XXXXXX")"
trap 'rm -f "$values"' EXIT
ROOT="$ROOT" perl -I"$KEEL/lib" -MKeelTooling -e '
  my $product = eval { KeelTooling::product($ENV{ROOT}) } or do { print STDERR $@; exit 1 };
  my $file = $product->{repository}{rules};
  if (!-f $file) { print STDERR "conventions: the rule file $file is missing (the product file\x27s repository.rules)\n"; exit 1 }
  my $rules = eval { KeelTooling::rules($file) } or do { print STDERR $@; exit 1 };
  my %last;
  $last{$_->{verb}} = $_->{args} for @$rules;
  print join "\0", $file, $product->{repository}{branches}{protected}, $product->{repository}{branches}{integration} // "",
    ($last{ids} || [""])->[0], join("|", @{ $last{types} || [] }), ($last{"types-table"} || [""])->[0], "";
' > "$values" || exit 1
{ IFS= read -r -d '' RULES; IFS= read -r -d '' PROTECTED; IFS= read -r -d '' INTEGRATION
  IFS= read -r -d '' PLAN_IDS; IFS= read -r -d '' TYPES; IFS= read -r -d '' TYPES_TABLE; } < "$values"

# The commit types: the types line, or the first column of the table the types-table line names, as
# "| `<type>` | ..." rows.
commit_types() {
  local types="$TYPES"
  if [ -z "$types" ] && [ -n "$TYPES_TABLE" ]; then
    types="$(sed -n 's/^| `\([a-z]*\)` | .*/\1/p' "$TYPES_TABLE" 2>/dev/null | paste -sd '|' -)"
    [ -n "$types" ] || { err "$TYPES_TABLE: no commit type table (rule file types-table)"; exit 1; }
  fi
  [ -n "$types" ] || { err "$RULES: name the commit types with a types or types-table line"; exit 1; }
  printf '%s' "$types"
}

perl_match() {
  perl -CSA -e 'my ($flags, $re, $text) = @ARGV; exit((($flags eq "i") ? $text =~ /$re/i : $text =~ /$re/) ? 0 : 1)' "$1" "$2" "$3"
}

ids_in() {
  local flags="$1" text="$2"
  [ -n "$PLAN_IDS" ] && perl_match "$flags" "$PLAN_IDS" "$text"
}

check_subject() {
  local subject="$1" types summary ok=0
  types="$(commit_types)"
  if ! printf '%s' "$subject" | grep -Eq "^($types)(\([a-z0-9][a-z0-9-]*\))?!?: [^ ]"; then
    err "'$subject': write <type>(<optional-scope>): <summary>, with a type from ${types//|/, }"
    return 1
  fi
  summary="${subject#*: }"
  case "$summary" in [[:upper:]]*) err "'$subject': start the summary with a lowercase letter"; ok=1 ;; esac
  case "$summary" in *.) err "'$subject': drop the trailing period"; ok=1 ;; esac
  perl -CSA -e 'exit(length($ARGV[0]) < 70 ? 0 : 1)' "$subject" \
    || { err "'$subject': keep it under 70 characters"; ok=1; }
  if perl_match "" "$EMOJI" "$subject"; then err "'$subject': remove the emoji"; ok=1; fi
  if ids_in "" "$subject"; then err "'$subject': remove plan identifiers"; ok=1; fi
  return $ok
}

check_branch() {
  local branch="$1" types ok=0
  types="$(commit_types)"
  printf '%s' "$branch" | grep -Eq "^($types)/[a-z0-9]+(-[a-z0-9]+)*$" \
    || { err "'$branch': name topic branches <type>/<short-title>, lowercase and hyphenated"; ok=1; }
  if ids_in i "$branch"; then err "'$branch': remove plan identifiers"; ok=1; fi
  return $ok
}

# A commit message, as the commit-msg hook gets it: comment lines dropped, the subject checked as
# above, and the whole text for emoji and plan identifiers. Merge commits keep git's own subject.
check_message() {
  local text subject ok=0
  text="$(grep -v '^#' "$1" || true)"
  subject="$(printf '%s\n' "$text" | grep -m 1 -v '^[[:space:]]*$' || true)"
  case "$subject" in
    "Merge "*) return 0 ;;
  esac
  check_subject "$subject" || ok=1
  if perl_match "" "$EMOJI" "$text"; then err "the commit message: remove the emoji"; ok=1; fi
  if ids_in "" "$text"; then err "the commit message: remove plan identifiers"; ok=1; fi
  return $ok
}

check_pr() {
  local section subject ok=0 topic=1 bot=0
  check_subject "${PR_TITLE:?}" || ok=1
  # The branch flow (the product file's repository.branches).
  if [ -n "$INTEGRATION" ]; then
    case "${BASE_REF:?}" in
      "$INTEGRATION") ;;
      "$PROTECTED")
        topic=0
        [ "${HEAD_REF:?}" = "$INTEGRATION" ] || { err "only $INTEGRATION may be merged into $PROTECTED, not ${HEAD_REF}"; ok=1; } ;;
      *) err "pull requests go into $INTEGRATION, and $INTEGRATION into $PROTECTED, not ${BASE_REF}"; ok=1 ;;
    esac
  else
    [ "${BASE_REF:?}" = "$PROTECTED" ] || { err "pull requests go into $PROTECTED, not ${BASE_REF}"; ok=1; }
  fi
  # Dependabot names its own branches and writes its own body, so only its title and commit subjects
  # are checked.
  case "${HEAD_REF:?}" in
    dependabot/*) bot=1 ;;
    *) [ "$topic" = 0 ] || check_branch "$HEAD_REF" || ok=1 ;;
  esac
  # Matched in the shell, not through a pipeline: `grep -q` with `pipefail` reports a broken pipe
  # as a missing section. The newlines go outside the substitution, which drops trailing newlines, so
  # a heading on the body's first or last line still sits between two.
  local body newline=$'\n'
  body="$newline$(printf '%s' "${PR_BODY-}" | tr -d '\r')$newline"
  for section in '## Summary' '## Why' '## Test plan'; do
    [ "$bot" = 0 ] || break
    case "$body" in
      *"$newline$section$newline"*) ;;
      *) err "the pull request body needs a '$section' section"; ok=1 ;;
    esac
  done
  # The range is listed here rather than inside a process substitution, whose failure the shell
  # never sees. Each subject is listed after a '>', so an empty one still makes a line.
  local range subjects
  range="${BASE_SHA:?}..${HEAD_SHA:?}"
  subjects="$(git log --no-merges --format='>%s' "$range")" \
    || { err "git can't list the commits in $range"; ok=1; subjects=; }
  if [ -n "$subjects" ]; then
    while IFS= read -r subject; do
      check_subject "${subject#>}" || ok=1
    done <<< "$subjects"
  fi
  return $ok
}

check_files() {
  local ok=0 list
  list="$(mktemp "${TMPDIR:-/tmp}/keel-conventions.XXXXXX")"
  trap 'rm -f "$list"' RETURN
  # Tracked files and the new ones git would add, so a check before the first `git add` sees them.
  git ls-files -z --cached --others --exclude-standard > "$list"

  # A vendored copy is never edited: every file matches the hash list sync.sh wrote. Every copy but
  # Keel's own tooling/ is a vendored one, so deleting the hash list never switches the check off.
  if [ "$(cd "$KEEL" && pwd -P)" != "$(cd "$ROOT" && pwd -P)/tooling" ]; then
    KEEL="$KEEL" ROOT="$ROOT" perl -I"$KEEL/lib" -MKeelTooling -e '
      (my $dir = $ENV{KEEL}) =~ s{^\Q$ENV{ROOT}\E/}{};
      chdir $ENV{ROOT} or die;
      my @problems = KeelTooling::vendored_problems($dir);
      print STDERR "conventions: $_; never edit a vendored file, vendor it again with sync.sh\n" for @problems;
      exit(@problems ? 1 : 0);' || ok=1
  fi

  LIST="$list" RULES="$RULES" EMOJI="$EMOJI" PLAN_IDS="$PLAN_IDS" KEEL="$KEEL" perl -I"$KEEL/lib" -MKeelTooling - <<'PERL' || ok=1
use strict;
use warnings;
use utf8;
binmode STDERR, ":encoding(UTF-8)";
use Cwd ();
use JSON::PP ();

my $bad = 0;
sub refuse { my ($where, $why) = @_; print STDERR "conventions: $where: $why\n"; $bad = 1 }
sub read_file { return KeelTooling::read_bytes($_[0]) }

my $rules = eval { KeelTooling::rules($ENV{RULES}) } or do { print STDERR $@; exit 1 };
my $emoji = qr/$ENV{EMOJI}/;
my $plan_ids = $ENV{PLAN_IDS} ne "" ? qr/$ENV{PLAN_IDS}/ : undef;
my $unsafe = qr/\@unchecked\s+Sendable|\bnonisolated\(unsafe\)|\bunowned\(unsafe\)|\b(?:Autoreleasing)?Unsafe(?:Mutable)?(?:Raw)?(?:Buffer)?Pointer\b|\bOpaquePointer\b|\bunsafeBitCast\b/;

# The checks a refuse line may name, each with what it finds in one line, or a whole-file check.
my %line_checks = map { $_ => 1 } qw(emoji ids home whitespace conflict links trap test-home domain);
my %file_checks = map { $_ => 1 } qw(json);

my (@refuse, @caps, @line_caps, @safety, @require, @require_in, @symlinks, @registers, @rule_texts);
my ($size_cap, $size_in, $words, $allow, $single, $single_in, $decisions, $manifests);
# The verbs read before the files are checked; each still needs its argument.
my %read_before = (ids => "<pattern>", types => "<type>...", "types-table" => "<file>", check => "<script>");
for my $rule (@$rules) {
  my ($verb, @args) = ($rule->{verb}, @{ $rule->{args} });
  my $where = $rule->{where};
  # A line short of its arguments is refused and skipped.
  my $need = sub { return 1 if @args >= $_[1]; refuse($where, "write $verb $_[0]"); return 0 };
  if ($read_before{$verb}) { $need->($read_before{$verb}, 1); next }
  elsif ($verb eq "require") { $need->("<path>...", 1) or next; push @require, @args }
  elsif ($verb eq "require-in") { $need->("<folder pattern> <name>", 2) or next; push @require_in, [@args] }
  elsif ($verb eq "symlink") { $need->("<name> <target>", 2) or next; push @symlinks, [@args] }
  elsif ($verb eq "cap" || $verb eq "line-cap") {
    $need->("<number> <pattern>...", 2) or next;
    if ($args[0] !~ /^[1-9][0-9]*$/) { refuse($where, "write $verb <number> <pattern>..."); next }
    push @{ $verb eq "cap" ? \@caps : \@line_caps }, [shift @args, KeelTooling::selector(@args), join(" ", @args)];
  }
  elsif ($verb eq "size-cap") {
    $need->("<bytes> <pattern>...", 2) or next;
    if ($args[0] !~ /^[1-9][0-9]*$/) { refuse($where, "write size-cap <bytes> <pattern>..."); next }
    $size_cap = shift @args;
    $size_in = KeelTooling::selector(@args);
  }
  elsif ($verb eq "refuse") {
    $need->("<check> <pattern>...", 2) or next;
    my $check = shift @args;
    if (!$line_checks{$check} && !$file_checks{$check}) { refuse($where, "\"$check\" is no check; name one of " . join(", ", sort keys %line_checks, keys %file_checks)); next }
    refuse($where, "refuse ids needs an ids line") if $check eq "ids" && !defined $plan_ids;
    push @refuse, [$check, KeelTooling::selector(@args)];
  }
  elsif ($verb eq "safety") { $need->("<pattern>...", 1) or next; push @safety, KeelTooling::selector(@args) }
  elsif ($verb eq "domain-words") { $need->("<list> <allow list>", 2) or next; ($words, $allow) = @args }
  elsif ($verb eq "single-home") { $need->("<file> <pattern>...", 2) or next; $single = shift @args; $single_in = KeelTooling::selector(@args) }
  elsif ($verb eq "decisions") { $need->("<folder>/", 1) or next; $decisions = $args[0] =~ s{/?$}{/}r }
  elsif ($verb eq "manifests") { $need->("<folder>/", 1) or next; $manifests = $args[0] =~ s{/?$}{/}r }
  elsif ($verb eq "state-register" && @args && $args[0] eq "none") {
    # The shared rule makes a register optional: a product that keeps none says so here.
    if (@args > 1) { refuse($where, "write state-register none alone, or state-register <register> <decisions folder> <patterns file> <code pattern>..."); next }
    print STDERR "conventions: $where: note: this repository keeps no state register, which the shared file-over-app rule allows; the state-register check has nothing to enforce\n";
  }
  elsif ($verb eq "state-register") {
    $need->("<register> <decisions folder> <patterns file> <code pattern>...", 4) or next;
    my ($register, $records, $patterns) = splice @args, 0, 3;
    push @registers, { where => $where, register => $register, records => $records =~ s{/?$}{/}r, patterns => $patterns, code => KeelTooling::selector(@args) };
  }
  elsif ($verb eq "rule-text") { $need->("<file> <name>", 2) or next; push @rule_texts, { where => $where, file => $args[0], name => $args[1] } }
  else { refuse($where, "\"$verb\" is no verb of the rule file (tooling/README.md)") }
}

# The domain words: one lowercase word per line, from a file or every .txt file of a folder, with
# reviewed exceptions, one "<word> <path> <reason>" per line.
my (%deny, %allow_word);
if (defined $words) {
  my @lists = -d $words ? sort(glob("$words/*.txt")) : ($words);
  for my $file (@lists) {
    my $n = 0;
    for my $line (split /\n/, read_file($file) // "") {
      $n++;
      $line =~ s/#.*//;
      next if $line =~ /^\s*$/;
      if ($line =~ /^\s*([a-z0-9]+)\s*$/) { $deny{$1} = 1 } else { refuse("$file:$n", "write one lowercase word of letters and digits") }
    }
  }
  refuse($words, "holds no words") unless %deny;
  my $n = 0;
  for my $line (split /\n/, read_file($allow) // "") {
    $n++;
    next if $line =~ /^\s*(?:#|$)/;
    my ($word, $path, $reason) = $line =~ /^(\S+)\s+(\S+)\s+(.*\S)\s*$/;
    if (!defined $reason) { refuse("$allow:$n", "write <word> <path> <reason>"); next }
    refuse("$allow:$n", "\"$word\" is not a domain word; remove the line") unless $deny{lc $word};
    refuse("$allow:$n", "$path does not exist; remove the line") unless -e $path;
    $allow_word{lc $word}{$path} = 1;
  }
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
  for my $path (keys %{ $allow_word{$word} || {} }) {
    return 1 if $file eq $path || ($path =~ m{/$} && index($file, $path) == 0);
  }
  return 0;
}

sub check_domain {
  my ($where, $file, $text) = @_;
  while ($text =~ /([A-Za-z][A-Za-z0-9]*)/g) {
    my $run = $1;
    $run =~ s/([a-z0-9])([A-Z])/$1 $2/g;
    $run =~ s/([A-Z]+)([A-Z][a-z])/$1 $2/g;
    for my $token (split / /, lc $run) {
      my $word = domain_word($token) or next;
      next if allowed($word, $file);
      refuse($where, "the domain word \"$token\"; build a generic building block ($allow for a reviewed exception)");
    }
  }
}

# Single-home facts: each pattern may appear only in its home file.
my @single;
if (defined $single) {
  my $n = 0;
  for my $line (split /\n/, read_file($single) // "") {
    $n++;
    next if $line =~ /^\s*(?:#|$)/;
    my ($pattern, $home) = split /\t+/, $line;
    if (!defined $home) { refuse("$single:$n", "write <pattern><tab><home>"); next }
    push @single, [qr/$pattern/, $home, $pattern];
  }
}

open(my $lf, "<:raw", $ENV{LIST}) or die "conventions: cannot read the file list\n";
my @files = do { local $/ = "\0"; map { chomp; $_ } <$lf> };
close $lf;
my %listed = map { $_ => 1 } @files;

for my $path (@require) { refuse($path, "missing; the rule file requires it") unless -e $path }
for my $r (@require_in) {
  my ($pattern, $name) = @$r;
  (my $glob = $pattern) =~ s{/?$}{/};
  for my $dir (sort glob($glob)) {
    next unless -d $dir;
    refuse("$dir$name", "missing; every folder $pattern holds one") unless -e "$dir$name";
  }
}

# Paths that differ only in case collide on the case-insensitive file system of a Mac.
my %seen_case;
for my $file (@files) {
  my @parts = split m{/}, $file;
  for my $i (0 .. $#parts) {
    my $path = join "/", @parts[0 .. $i];
    my $key = lc $path;
    refuse($path, "differs only in case from $seen_case{$key}") if exists $seen_case{$key} && $seen_case{$key} ne $path;
    $seen_case{$key} //= $path;
  }
}

my (%decision_files, %index_links);
for my $file (@files) {
  for my $s (@symlinks) {
    my ($name, $target) = @$s;
    if ($file =~ m{^(.*/)?\Q$target\E$}) {
      my $link = ($1 // "") . $name;
      refuse($link, "must be a symlink to $target") unless -l $link && readlink($link) eq $target;
    }
    if ($file =~ m{(?:^|/)\Q$name\E$}) {
      refuse($file, "must be a symlink to $target, with the rules in $target") unless -l $file && readlink($file) eq $target;
    }
  }
  next if -l $file || !-f $file;
  refuse($file, "larger than " . int($size_cap / 1024) . " KB; keep large inputs generated, not stored") if defined $size_cap && $size_in->($file) && -s $file > $size_cap;
  $decision_files{$1} = $file if defined $decisions && $file =~ m{^\Q$decisions\E([0-9]{4})-[a-z0-9-]+\.md$};
  if (defined $manifests && $file =~ m{^\Q$manifests\E([^/]+)/fixtures/([^/]+\.json)$}) {
    my ($area, $name) = ($1, $2);
    my $readmes = (read_file("$manifests$area/README.md") // "") . (read_file("$manifests$area/fixtures/README.md") // "");
    refuse($file, "is not listed in $manifests$area/README.md") unless index($readmes, $name) >= 0;
  }
  my @on = map { $_->[0] } grep { $_->[1]->($file) } @refuse;
  my %on = map { $_ => 1 } @on;
  my @capped = grep { $_->[1]->($file) } @caps;
  my ($line_cap) = map { $_->[0] } grep { $_->[1]->($file) } @line_caps;
  my $safety = grep { $_->($file) } @safety;
  my @facts = $single_in && $single_in->($file) ? @single : ();
  my $index = defined $decisions && $file eq "${decisions}README.md";
  next unless @on || @capped || defined $line_cap || $safety || @facts || $index;
  my $bytes = read_file($file);
  next unless defined $bytes;
  next if index($bytes, "\0") >= 0;
  my $text = $bytes;
  next unless utf8::decode($text);

  if ($on{json}) { eval { JSON::PP->new->decode($text); 1 } or refuse($file, "not valid JSON") }

  my @lines = split /\n/, $text, -1;
  pop @lines if @lines && $lines[-1] eq "";
  for my $c (@capped) {
    refuse($file, scalar(@lines) . " lines, over its cap of $c->[0]; shorten it or point at the spec") if @lines > $c->[0];
  }

  my $markdown = $file =~ /\.md$/;
  my ($fenced, @comments_above) = (0);
  for my $i (0 .. $#lines) {
    my $line = $lines[$i];
    my $where = "$file:" . ($i + 1);
    refuse($where, "a merge conflict marker") if $on{conflict} && $line =~ /^(?:<{7}|>{7}) /;
    refuse($where, "remove the emoji") if $on{emoji} && $line =~ $emoji;
    refuse($where, "remove the plan identifier \"$&\"") if $on{ids} && defined $plan_ids && $line =~ $plan_ids;
    refuse($where, "an absolute home path; use a path relative to the repository or the home folder") if $on{home} && $line =~ m{/Users/[A-Za-z0-9._-]+};
    if ($on{whitespace}) {
      refuse($where, "a carriage return; use LF line endings") if $line =~ /\r/;
      refuse($where, "trailing whitespace") if $line =~ /[ \t]+\r?$/;
    }
    $fenced = !$fenced if $markdown && $line =~ /^\s*(?:```|~~~)/;
    if (defined $line_cap && !$fenced && $line !~ /^\s*\|/ && length($line) > $line_cap) {
      refuse($where, length($line) . " characters, over the line cap of $line_cap; split it");
    }
    if ($on{links} && $markdown && !$fenced) {
      (my $plain = $line) =~ s/`[^`]*`//g;
      while ($plain =~ /\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g) {
        my $target = $1;
        next if $target =~ m{^(?:[a-z][a-z0-9+.-]*:|#|<)}i;
        $target =~ s/[#?].*$//;
        next if $target eq "";
        (my $base = $file) =~ s{/?[^/]+$}{};
        my $path = $target =~ m{^/} ? substr($target, 1) : ($base eq "" ? $target : "$base/$target");
        1 while $path =~ s{(?:^|/)\./}{/} || $path =~ s{[^/]+/\.\./}{};
        $path =~ s{^/}{};
        refuse($where, "links to $target, which does not exist") unless -e $path;
      }
    }
    if ($index) {
      $index_links{$1} = $where while $line =~ /\]\(([0-9]{4})-[a-z0-9-]+\.md\)/g;
    }
    for my $s (@facts) {
      my ($re, $home, $pattern) = @$s;
      next if $file eq $home || $file eq $single;
      refuse($where, "states a fact whose one home is $home ($pattern); point at it instead") if $line =~ $re;
    }
    # In Markdown only table rows are checked for domain words: prose may give an invented example.
    check_domain($where, $file, $line) if $on{domain} && %deny && (!$markdown || $line =~ /^\s*\|/);
    refuse($where, "a home folder in a test; tests use a disposable folder under the temporary directory")
      if $on{"test-home"} && $line =~ m{~/|/Users/|\bNSHomeDirectory\b|\bhomeDirectoryForCurrentUser\b};
    (my $code = $line) =~ s{//.*$}{};
    refuse($where, "\"$&\" outside tests; return a typed error") if $on{trap} && $code =~ /\b(?:fatalError|preconditionFailure)\(/;
    if ($safety) {
      if ($code =~ /($unsafe)/) {
        my $hit = $1;
        refuse($where, "\"$hit\" needs a // SAFETY: comment on the line above stating the invariant")
          unless grep { m{^\s*//\s*SAFETY:\s*\S} } @comments_above;
      }
      if ($line =~ m{^\s*//}) { push @comments_above, $line } else { @comments_above = () }
    }
  }
}

for my $num (sort keys %decision_files) {
  refuse($decision_files{$num}, "has no row in the ${decisions}README.md index") unless $index_links{$num};
}
for my $num (sort keys %index_links) {
  refuse($index_links{$num}, "the index names record $num, which has no file") unless $decision_files{$num};
}

# The state register (spec/state-register/README.md): its shape, then what the schema cannot
# say, then every call-site tag and every line that creates persistent state in the code it covers.
my $TAG = qr{(?://+|#+|--|/\*+|<!--)\s*state:\s*(.*?)\s*(?:\*+/|-->)?\s*$};
for my $r (@registers) {
  my ($register, $records) = ($r->{register}, $r->{records});
  my $data = eval { KeelTooling::state_register($register) };
  if (!$data) { (my $why = $@) =~ s/^keel: //; chomp $why; refuse($r->{where}, $why); next }
  my %allowed = map { $_ => 1 } @{ $data->{allowedClasses} };
  my %indexed;
  my $index = read_file("${records}README.md") // "";
  $indexed{$1} = 1 while $index =~ /\]\(([0-9]{4})-[a-z0-9-]+\.md\)/g;
  my %items;
  for my $list (qw(entries elsewhere system)) {
    my @list = @{ $data->{$list} || [] };
    for my $i (0 .. $#list) {
      my $item = $list[$i];
      my $at = "$register at /$list/$i";
      my $name = $item->{name};
      refuse($at, "\"$name\" names another entry too; give each its own name") if $items{$name};
      $items{$name} = { writers => KeelTooling::selector(@{ $item->{writers} }), any => scalar @{ $item->{writers} } };
      refuse($at, "the class $item->{class} is not in allowedClasses; allowing another class is a change to the shared rule")
        if defined $item->{class} && !$allowed{$item->{class}};
      if (defined $item->{where}) {
        my ($place) = $item->{where} =~ /^<([^>]+)>/;
        refuse($at, "where starts at <$place>, which places does not declare") unless exists $data->{places}{$place};
      }
      if ($item->{record} !~ m{^\Q$records\E([0-9]{4})-[a-z0-9-]+\.md$} || !-f $item->{record}) {
        refuse($at, "the record $item->{record} is no decision record in $records");
      } elsif (!$indexed{$1}) {
        refuse($at, "the record $item->{record} has no row in the ${records}README.md index");
      }
      refuse($at, "the spec $item->{spec} does not exist") if defined $item->{spec} && !-e $item->{spec};
      for my $writer (@{ $item->{writers} }) {
        my $match = KeelTooling::selector($writer);
        refuse($at, "the writer $writer matches no file; remove it or fix the path") unless grep { $match->($_) } @files;
      }
    }
  }
  # One Perl pattern a line: an API that creates persistent state, in the product's languages.
  my ($patterns_text, @patterns) = (read_file($r->{patterns}));
  if (!defined $patterns_text) { refuse($r->{where}, "the patterns file $r->{patterns} is missing"); next }
  my $n = 0;
  for my $line (split /\n/, $patterns_text) {
    $n++;
    next if $line =~ /^\s*(?:#|$)/;
    my $re = eval { qr/$line/ } or do { refuse("$r->{patterns}:$n", "not a Perl pattern"); next };
    push @patterns, $re;
  }
  for my $file (grep { $r->{code}->($_) } @files) {
    next if -l $file || !-f $file;
    my $bytes = read_file($file);
    next unless defined $bytes && index($bytes, "\0") < 0;
    my @lines = split /\n/, $bytes, -1;
    my $tagged_above = 0;
    for my $i (0 .. $#lines) {
      my $where = "$file:" . ($i + 1);
      my $tagged = 0;
      if ($lines[$i] =~ $TAG) {
        my $name = $1;
        $tagged = 1;
        if (!$items{$name}) {
          refuse($where, "the tag names \"$name\", which $register does not list");
        } elsif (!$items{$name}{any} || !$items{$name}{writers}->($file)) {
          refuse($where, "writes \"$name\", but none of its writers in $register matches $file; add it");
        }
      }
      if (!$tagged && !$tagged_above && grep { $lines[$i] =~ $_ } @patterns) {
        refuse($where, "creates persistent state without a state: <entry> tag on this line or the line above ($register)");
      }
      # Only a line that holds nothing but the tag covers the line below it.
      $tagged_above = $tagged && $lines[$i] =~ /^\s*$TAG/;
    }
  }
}

# Shared rule texts (tooling/README.md, Shared rules): each file carries the block of its rule from
# this tooling's repo/rules/, byte for byte, between the rule's begin and end lines.
my $root = Cwd::realpath(".");
for my $t (@rule_texts) {
  my ($file, $name) = ($t->{file}, $t->{name});
  my $source = "$ENV{KEEL}/repo/rules/$name.md";
  (my $shown = $source) =~ s{^\Q$root\E/}{};
  my $rule = $name =~ /^[a-z0-9]+(?:-[a-z0-9]+)*$/ ? read_file($source) : undef;
  if (!defined $rule) { refuse($t->{where}, "\"$name\" is no shared rule of this tooling (repo/rules/)"); next }
  my $text = read_file($file);
  if (!defined $text) { refuse($file, "missing; the rule file requires the shared rule $name in it"); next }
  my ($begin, $end) = ("<!-- $name: begin -->", "<!-- $name: end -->");
  my @lines = split /\n/, $text, -1;
  my @begins = grep { $lines[$_] eq $begin } 0 .. $#lines;
  my @ends = grep { $lines[$_] eq $end } 0 .. $#lines;
  if (!@begins || !@ends || $ends[0] < $begins[0]) { refuse($file, "holds no block from \"$begin\" to \"$end\"; copy it from $shown"); next }
  if (@begins > 1 || @ends > 1) { refuse($file, "holds the $name block more than once; keep one"); next }
  my @want = split /\n/, $rule, -1;
  pop @want if @want && $want[-1] eq "";
  my @have = @lines[$begins[0] .. $ends[0]];
  for my $i (0 .. ($#want > $#have ? $#want : $#have)) {
    next if defined $want[$i] && defined $have[$i] && $want[$i] eq $have[$i];
    my $line = $begins[0] + ($i > $#have ? $#have : $i) + 1;
    refuse("$file:$line", "differs from the shared rule $name; copy the block from $shown byte for byte");
    last;
  }
}

exit $bad;
PERL

  # A repository's own checks, each run from the root with the file list on standard input.
  local script
  while IFS= read -r script; do
    [ -n "$script" ] || continue
    if [ ! -x "$script" ]; then err "$RULES: the check $script is missing or not executable"; ok=1; continue; fi
    "./$script" < "$list" || ok=1
  done < <(RULES="$RULES" perl -I"$KEEL/lib" -MKeelTooling -e '
    my $rules = eval { KeelTooling::rules($ENV{RULES}) } or exit 0;
    print "$_->{args}[0]\n" for grep { $_->{verb} eq "check" && @{ $_->{args} } } @$rules;')
  return $ok
}

case "${1:-files}" in
  files) check_files ;;
  subject) check_subject "${2:?usage: conventions.sh subject <text>}" ;;
  branch) check_branch "${2:?usage: conventions.sh branch <name>}" ;;
  message) check_message "${2:?usage: conventions.sh message <file>}" ;;
  pr) check_pr ;;
  *) err "unknown check '$1'"; exit 2 ;;
esac
