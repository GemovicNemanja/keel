#!/usr/bin/env bash
# Decides whether a tree export.sh wrote may be published, and says why not.
#
#   check.sh <dir>                  every check but the secret scan
#   check.sh --secrets <dir>        also scans with gitleaks, which must be installed
#
# It refuses an excluded path, a link, a file over 5 MB, a private block left behind, a mention of
# what the mirror leaves out, a private address or name, a plan identifier outside fixtures, an
# email address outside the allowed domains, a Markdown link to a file the tree does not hold, a
# citation of a section the derived documents leave out, and, when the product file names a change
# log, a change log that is missing or out of shape. With --secrets it also refuses anything gitleaks
# finds. The product file's public keys (spec/update/README.md) hold the mentions, the words, the
# extra email domains, the records folder, the change log and the gitleaks configuration; the plan
# identifiers come from the conventions rule file's ids line, their one home.
set -euo pipefail
export LC_ALL=C

KEEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"

SECRETS=0
if [ "${1:-}" = --secrets ]; then SECRETS=1; shift; fi
[ $# -eq 1 ] && [ -d "$1" ] || { echo "usage: check.sh [--secrets] <dir>" >&2; exit 2; }
DIR="$(cd "$1" && pwd)"

ok=0
REPO="$REPO" DIR="$DIR" perl -I"$KEEL/lib" -MKeelTooling -CS -e '
  use strict;
  use utf8;
  use warnings;
  # A fixture may name an unpaired surrogate on purpose; matching paths against it is still sound.
  no warnings "surrogate";
  use File::Find qw(find);

  my ($dir, $root) = ($ENV{DIR}, $ENV{REPO});
  my $product = eval { KeelTooling::product($root) } or do { print STDERR $@ =~ s/^keel:/check:/r; exit 1 };
  my $public = $product->{public} or do { print STDERR "check: the product file has no public keys (spec/update/README.md)\n"; exit 1 };
  my $rules = eval { KeelTooling::rules("$root/$product->{repository}{rules}") } or do { print STDERR $@ =~ s/^keel:/check:/r; exit 1 };
  my $ids = KeelTooling::ids($rules);
  my $plan_ids = defined $ids ? qr/$ids/ : undef;
  my $overlay = "$root/$public->{overlay}";
  my $records = $public->{records};
  my $changelog = $public->{changelog};
  my $bad = 0;
  sub refuse { my ($where, $why) = @_; print STDERR "check: $where: $why\n"; $bad = 1 }

  open(my $mf, "<:encoding(UTF-8)", "$root/$public->{manifest}") or die "check: cannot read $public->{manifest}\n";
  my (@exclude, %derived);
  while (my $line = <$mf>) {
    next if $line =~ /^\s*(?:#|$)/;
    my ($verb, @args) = split " ", $line;
    push @exclude, $args[0] if $verb eq "exclude";
    if ($verb eq "derive") {
      my ($to, $from, undef, @sections) = @args;
      $derived{$to} = { from => $from, sections => { map { $_ => 1 } @sections } };
    }
  }
  close $mf;

  # Mentions of what the public tree leaves out, which would point at nothing, each refused except
  # in the folders it names; and private addresses and names, refused in any case.
  my @mentions = map { [qr/$_->{pattern}/, $_->{allowedIn} || []] } @{ $public->{mentions} };
  my @words = map { qr/$_/i } @{ $public->{words} };
  my $address = qr/[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})/;
  my $domains = join "|", "example\\.(?:com|org|net|invalid|internal)", qw(example invalid test localhost), "users\\.noreply\\.github\\.com",
    map { quotemeta } @{ $public->{emailDomains} };
  my $allowed_domain = qr/(?:^|\.)(?:$domains)$/i;
  my @unlinked = @{ $public->{unlinked} };

  # The numbered headings each derived document holds, for its citations.
  my %headings;
  for my $doc (keys %derived) {
    open(my $fh, "<:encoding(UTF-8)", "$dir/$doc") or do { refuse($doc, "missing"); next };
    my $fenced = 0;
    while (my $line = <$fh>) {
      $fenced = !$fenced if $line =~ /^\s*(?:```|~~~)/;
      next if $fenced;
      $headings{$doc}{$1} = 1 if $line =~ /^#{2,4} ([0-9]+(?:\.[0-9]+)*)\.? /;
    }
    close $fh;
  }

  my $run = qr/`?,?\s*(?:§|sections?\s+)((?:§?[0-9]+(?:\.[0-9]+)*(?:\s*(?:[–-]|,|and|or|to)\s*)?)+)/;
  # One compiled pattern for each document: a pattern built inside the loop over lines would be
  # compiled again for every line.
  my %citation = map { $_ => qr/\Q$_\E$run/ } keys %derived;

  # A section a document leaves out is refused, except in a record, which is immutable; a
  # subsection must have its heading, except where the section numbers no subsections and the
  # citation names an item of its list.
  sub check_citation {
    my ($where, $doc, $section, $record) = @_;
    my $top = (split /\./, $section)[0];
    if (!$derived{$doc}{sections}{$top}) {
      refuse($where, "cites $doc §$section, a section the public $doc leaves out") unless $record;
      return;
    }
    return if $headings{$doc}{$section};
    my $numbered = grep { /^\Q$top\E\./ } keys %{ $headings{$doc} };
    refuse($where, "cites $doc §$section, which $doc has no heading for") if $numbered || $section eq $top;
  }

  my %present;
  my @files;
  find({ no_chdir => 1, wanted => sub {
    if ($File::Find::name =~ m{/\.git$}) { $File::Find::prune = 1; return }
    return unless -f $File::Find::name || -l $File::Find::name;
    push @files, $File::Find::name;
    (my $rel = $File::Find::name) =~ s{^\Q$dir\E/}{};
    $present{$rel} = 1;
    my $parent = $rel;
    $present{$parent} = 1 while $parent =~ s{/[^/]+$}{};
  } }, $dir);

  sub normalize {
    my ($path) = @_;
    my @parts;
    for my $part (split m{/}, $path) {
      next if $part eq "" || $part eq ".";
      if ($part eq "..") { return undef unless @parts; pop @parts } else { push @parts, $part }
    }
    return join "/", @parts;
  }

  for my $file (sort @files) {
    (my $rel = $file) =~ s{^\Q$dir\E/}{};
    if (-l $file) { refuse($rel, "a link; the public tree holds only files"); next }
    # The overlay is written on top last, so a file it supplies is published even where the
    # manifest leaves out the copy in the private tree.
    my $from_overlay = -e "$overlay/$rel";
    for my $pattern ($from_overlay ? () : @exclude) {
      my $hit = $pattern =~ m{^\*\*/(.+)$} ? ($rel eq $1 || $rel =~ m{/\Q$1\E$})
              : $pattern =~ m{/$} ? index($rel, $pattern) == 0
              : $rel eq $pattern;
      refuse($rel, "an excluded path ($public->{manifest})") if $hit;
    }
    refuse($rel, "larger than 5 MB") if -s $file > 5 * 1024 * 1024;
    my $bytes = KeelTooling::read_bytes($file);
    if (!defined $bytes) { refuse($rel, "unreadable"); next }
    next if index($bytes, "\0") >= 0;
    my $text = $bytes;
    utf8::decode($text) or next;
    my $fixture = $rel =~ m{(?:^|/)fixtures/};
    my $record = defined $records && index($rel, $records) == 0;
    my $markdown = $rel =~ /\.md$/;
    (my $base = $rel) =~ s{/?[^/]+$}{};
    my $doc_self = $derived{$rel};
    my $is_changelog = defined $changelog && $rel eq $changelog;
    my ($n, $fenced, $log_fenced, @above) = (0, 0, 0);
    for my $line (split /\n/, $text) {
      $n++;
      my $where = "$rel:$n";
      if ($is_changelog) {
        $log_fenced = !$log_fenced if $line =~ /^\s*(?:```|~~~)/;
        # A bare #<number> on GitHub links to an issue or pull request of the public repository,
        # which holds none of the private repository`s.
        refuse($where, "the bare \"$1\", which GitHub links to an issue the public repository does not have")
          if $line =~ /(?<![\w&\/])(#[0-9]+)\b/;
        if (!$log_fenced && $line =~ /^## /) {
          if ($line =~ /^## ([0-9]+)\.([0-9]+)\.([0-9]+) - ([0-9]{4}-[0-9]{2}-[0-9]{2})$/) {
            my @version = ($1, $2, $3);
            my $date = $4;
            if (@above) {
              my ($v, $d) = @above;
              my $order = $version[0] <=> $v->[0] || $version[1] <=> $v->[1] || $version[2] <=> $v->[2];
              refuse($where, "version " . join(".", @version) . " is not below the version above it, " . join(".", @$v)
                . "; sections go newest first, each version once") if $order >= 0;
              refuse($where, "dated $date, after the version above it ($d)") if $date gt $d;
            }
            @above = ([@version], $date);
          } else {
            refuse($where, "a section heading that is not \"## <major>.<minor>.<patch> - <YYYY-MM-DD>\"");
          }
        }
      }
      refuse($where, "a private block marker the export left") if $line =~ /public-mirror:/;
      for my $m (@mentions) {
        my ($re, $allowed) = @$m;
        next unless $line =~ $re;
        my $hit = $&;
        refuse($where, "names \"$hit\", which the public repository leaves out")
          unless grep { index($rel, $_) == 0 } @$allowed;
      }
      for my $word (@words) { refuse($where, "names \"$&\", a private address or name") if $line =~ $word }
      refuse($where, "the plan identifier \"$&\"") if defined $plan_ids && !$fixture && $line =~ $plan_ids;
      # Most lines hold no at sign, and the address pattern scans a long line once for every place
      # it could start, so the test for one comes first.
      while (index($line, "@") >= 0 && $line =~ /$address/g) {
        my ($whole, $domain) = ($&, $1);
        next if $domain =~ $allowed_domain || $domain =~ /\.(?:png|svg|jpg)$/i;
        refuse($where, "the email address \"$whole\"");
      }
      # Citations of a derived document, then what is left of the line for a derived document`s
      # own bare section signs.
      my $rest = $line;
      for my $doc (keys %derived) {
        next if index($line, $doc) < 0;
        my $cite = $citation{$doc};
        while ($line =~ /$cite/g) {
          check_citation($where, $doc, $_, $record) for $1 =~ /([0-9]+(?:\.[0-9]+)*)/g;
        }
        $rest =~ s/$cite//g;
      }
      if ($doc_self) {
        $fenced = !$fenced if $line =~ /^\s*(?:```|~~~)/;
        next if $fenced;
        # A line that names the other derived document, such as "with their ARCHITECTURE.md
        # sections: gates (§4.2–§4.4)", cites that document with its bare section signs.
        my ($other) = grep { $_ ne $rel && $rest =~ /\Q$_\E/ } keys %derived;
        check_citation($where, $other // $rel, $_, 0) for $rest =~ /(?<![\w.])§([0-9]+(?:\.[0-9]+)*)/g;
      }
      if ($markdown && !$fenced) {
        while ($line =~ /\]\(([^)\s]+)(?:\s+"[^"]*")?\)|\b(?:src|srcset)="([^"]+)"/g) {
          my $target = $1 // $2;
          next if $target =~ m{^(?:[a-z][a-z0-9+.-]*:|#|<)}i;
          $target =~ s/[#?].*$//;
          next if $target eq "";
          my $resolved = $target =~ m{^/} ? normalize($target) : normalize("$base/$target");
          next if $record && defined $resolved && grep { index($resolved, $_) == 0 } @unlinked;
          refuse($where, "links to $target, which the public tree does not hold")
            unless defined $resolved && ($present{$resolved} || $resolved eq "");
        }
      }
    }
  }
  refuse($changelog, "missing; the public repository keeps each version\x27s notes there")
    if defined $changelog && !$present{$changelog};
  exit $bad;
' || ok=1

if [ "$SECRETS" = 1 ]; then
  config="$(KEEL_ROOT="$REPO" "$KEEL/product.sh" get public.gitleaks)"
  config="${config:+$REPO/$config}"
  config="${config:-$KEEL/public/gitleaks.toml}"
  command -v gitleaks >/dev/null || { echo "check: --secrets needs gitleaks on PATH" >&2; exit 1; }
  if ! gitleaks dir --no-banner --redact --exit-code 1 -l error --config "$config" "$DIR"; then
    echo "check: gitleaks found secrets in $DIR" >&2
    ok=1
  fi
fi

if [ "$ok" = 0 ]; then echo "check: $DIR may be published"; fi
exit "$ok"
