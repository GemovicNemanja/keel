#!/usr/bin/env bash
# Writes the public mirror's tree, as the product file's manifest defines it, to an empty or absent
# folder: the tracked files minus the excluded paths, with the private blocks removed, the derived
# documents generated, their sources' citations rewritten and the overlay laid on top.
#
#   export.sh <out>                 from the working tree's tracked files and the new ones git would add
#   export.sh --ref <ref> <out>     from a commit, as a release publishes it
#
# The product file's public keys (spec/update/README.md) name the manifest, the folder of the derived
# documents' heads, the overlay, the private repository's issue links, the other repositories whose
# documents are cited by name, and the folders whose links lose their target. With --ref, the product
# file, the manifest, the heads and the overlay come from that commit.
#
# A symbolic link becomes a regular file holding what the exported tree holds at its target, so a
# tree whose sources link to a file elsewhere in the repository still builds. Its target, and every
# link on the way to it, is a relative path inside the repository to a file the export writes.
#
# It writes nothing outside <out> and never decides whether the result may be published: check.sh
# does. It refuses an unbalanced private block, a malformed manifest line, a derived section that
# is missing from its source, and a link whose target is outside the repository, absolute, missing,
# a folder, excluded or a loop. The manifest's format is in tooling/README.md.
set -euo pipefail
export LC_ALL=C

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)"
REPO="${KEEL_ROOT:-$(git rev-parse --show-toplevel)}"
cd "$REPO"

usage() { echo "usage: export.sh [--ref <ref>] <out>" >&2; exit 2; }

REF=""
if [ "${1:-}" = --ref ]; then
  [ $# -ge 2 ] || usage
  REF="$2"
  shift 2
fi
[ $# -eq 1 ] || usage
OUT="$1"
[ -n "$OUT" ] || usage
if [ -e "$OUT" ] && [ -n "$(ls -A "$OUT")" ]; then
  echo "export: $OUT is not empty" >&2
  exit 1
fi
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

# The source tree: the working tree's tracked files, or the commit's files in a scratch copy, so
# both paths below read one folder.
if [ -n "$REF" ]; then
  git rev-parse --verify --quiet "$REF^{commit}" >/dev/null || { echo "export: no commit $REF" >&2; exit 1; }
  SRC="$(mktemp -d "${TMPDIR:-/tmp}/keel-public-src.XXXXXX")"
  trap 'rm -rf "$SRC"' EXIT
  git archive --format=tar "$REF" | tar -x -C "$SRC"
  LIST_CMD=(git ls-tree -r -z --name-only "$REF")
else
  SRC="$REPO"
  LIST_CMD=(git ls-files -z --cached --others --exclude-standard)
fi

"${LIST_CMD[@]}" | SRC="$SRC" OUT="$OUT" REF="$REF" perl -I"$LIB" -MKeelTooling -CS -e '
  use strict;
  use utf8;
  use warnings;
  use File::Basename qw(dirname);
  use File::Path qw(make_path);

  my ($src, $out) = ($ENV{SRC}, $ENV{OUT});
  my $product = eval { KeelTooling::product($src) } or do { print STDERR $@ =~ s/^keel:/export:/r; exit 1 };
  my $public = $product->{public} or die "export: the product file has no public keys (spec/update/README.md)\n";
  my ($heads, $overlay_dir) = ($public->{heads}, $public->{overlay});
  my $manifest = "$src/$public->{manifest}";
  open(my $mf, "<:encoding(UTF-8)", $manifest) or die "export: cannot read $public->{manifest}\n";
  my (@exclude, @derive);
  while (my $line = <$mf>) {
    chomp $line;
    next if $line =~ /^\s*(?:#|$)/;
    my ($verb, @args) = split " ", $line;
    if ($verb eq "exclude" && @args == 1) { push @exclude, $args[0] }
    elsif ($verb eq "derive" && @args >= 4 && $args[2] =~ /^(?:every|cited)$/) { push @derive, [@args] }
    else { die "export: $public->{manifest}: cannot read \"$line\"\n" }
  }
  close $mf;

  sub excluded {
    my ($path) = @_;
    for my $pattern (@exclude) {
      if ($pattern =~ m{^\*\*/(.+)$}) { return 1 if $path eq $1 || $path =~ m{/\Q$1\E$} }
      elsif ($pattern =~ m{/$}) { return 1 if index($path, $pattern) == 0 }
      else { return 1 if $path eq $pattern }
    }
    return 0;
  }

  sub write_bytes {
    my ($file, $bytes, $mode) = @_;
    make_path(dirname($file));
    open(my $fh, ">:raw", $file) or die "export: cannot write $file\n";
    print $fh $bytes;
    close $fh;
    chmod($mode & 07777, $file) if defined $mode;
  }

  sub read_bytes { return KeelTooling::read_bytes($_[0]) // die "export: cannot read $_[0]\n" }

  # A file with no NUL byte that decodes as UTF-8 is text; anything else, such as a fixture that
  # is invalid UTF-8 on purpose, is copied byte for byte.
  sub is_text { my ($bytes) = @_; return index($bytes, "\0") < 0 && utf8::decode(my $copy = $bytes) }

  # Removes every private block, refusing an unbalanced one so a typo never publishes a block.
  sub strip_private {
    my ($path, $bytes) = @_;
    return $bytes unless $bytes =~ /public-mirror:/;
    my (@kept, $open);
    my $n = 0;
    for my $line (split /(?<=\n)/, $bytes) {
      $n++;
      if ($line =~ /public-mirror: begin private/) {
        die "export: $path:$n: a private block opens inside another\n" if defined $open;
        $open = $n;
      } elsif ($line =~ /public-mirror: end private/) {
        die "export: $path:$n: a private block ends without one open\n" unless defined $open;
        undef $open;
      } elsif ($line =~ /public-mirror:/) {
        die "export: $path:$n: write \"public-mirror: begin private\" or \"public-mirror: end private\"\n";
      } elsif (!defined $open) {
        push @kept, $line;
      }
    }
    die "export: $path:$open: a private block never ends\n" if defined $open;
    return join "", @kept;
  }

  my @sources = do { my %seen; grep { !$seen{$_}++ } map { $_->[1] } @derive };
  my @other = @{ $public->{otherRepositories} };
  my @unlinked = @{ $public->{unlinked} };
  my $issues = $public->{issues};

  # A citation names the source document followed by a section: `PLAN.md` §4.3, PLAN.md
  # sections 2.3 and 2.4, AGENTS.md section 4.
  sub rewrite_citations {
    my ($bytes) = @_;
    # A document of another repository, cited by that repository`s name, is never one the export
    # derives, so it is held aside while this repository`s citations are rewritten.
    for my $name (@other) {
      for my $i (0 .. $#sources) {
        $bytes =~ s/(\Q$name\E\x27s (?:own )?`?)\Q$sources[$i]\E/$1\x{0}HELD-$i\x{0}/g;
      }
    }
    for my $d (@derive) {
      my ($to, $from, $mentions) = @$d;
      if ($mentions eq "every") { $bytes =~ s{(?<![\w./-])\Q$from\E\b}{$to}g; next }
      $bytes =~ s/\Q$from\E(?=`?,?\s*(?:§|sections?\s+[0-9]))/$to/g;
      $bytes =~ s/\]\(((?:\.\.\/)*)\Q$from\E([#)])/]($1$to$2/g;
    }
    # An issue of the private repository, such as the one a quarantined test names, is no link a
    # public reader can open, so the public tree says where it is kept instead.
    $bytes =~ s{\Q$issues\E/([0-9]+)}{issue $1 of the development repository}g if defined $issues;
    # A folder the mirror leaves out is no target a public reader can open, so a Markdown link into
    # it keeps its text and loses its target, which would only render as a broken link.
    for my $folder (@unlinked) { $bytes =~ s{\[([^\]\n]+)\]\((?:\.\./)*\Q$folder\E[^)\s]*\)}{$1}g }
    $bytes =~ s/\x{0}HELD-([0-9]+)\x{0}/$sources[$1]/g;
    return $bytes;
  }

  my @paths = do { local $/ = "\0"; map { chomp; $_ } <STDIN> };
  my %listed = map { $_ => 1 } @paths;

  # Follows a link one step at a time to the file it ends at. Git lists a link as one path and never
  # a path below a linked folder, so each step resolves by its parts against the folder of the link.
  # A step that leaves the repository, or lands on a path the export leaves out, would publish a
  # tree that does not build, or one holding what the manifest keeps private, so it is refused.
  sub resolve_link {
    my ($path) = @_;
    my ($at, %seen) = ($path);
    while (1) {
      my $target = readlink("$src/$at") // die "export: cannot read the link $at\n";
      die "export: $path links to $target, an absolute path; give a relative path inside the repository\n"
        if $target =~ m{^/};
      (my $folder = $at) =~ s{/?[^/]*$}{};
      my $resolved = KeelTooling::normalize_path("$folder/$target");
      die "export: $path links to $target, outside the repository; the export copies only a target inside it\n"
        if !defined $resolved || $resolved eq "";
      die "export: $path links to $resolved, which the manifest excludes\n" if excluded($resolved);
      die "export: $path links to $resolved, a loop of links\n" if $seen{$resolved}++;
      if (-l "$src/$resolved") { $at = $resolved; next }
      die "export: $path links to $resolved, a folder; the export copies only a link to a file\n" if -d "$src/$resolved";
      die "export: $path links to $resolved, which the source tree does not hold\n"
        unless $listed{$resolved} && -f "$src/$resolved";
      return $resolved;
    }
  }

  my $copied = 0;
  my @links;
  for my $path (@paths) {
    next if excluded($path);
    my $file = "$src/$path";
    if (-l $file) { push @links, [$path, resolve_link($path)]; next }
    # A tracked file deleted from the working tree is not part of the tree being exported.
    next if $ENV{REF} eq "" && !-e $file;
    die "export: $path is missing from the source tree\n" unless -f $file;
    my $bytes = read_bytes($file);
    if (is_text($bytes)) {
      utf8::decode($bytes);
      $bytes = rewrite_citations(strip_private($path, $bytes));
      utf8::encode($bytes);
    }
    write_bytes("$out/$path", $bytes, (stat $file)[2]);
    $copied++;
  }

  my %derived;
  for my $d (@derive) {
    my ($to, $from, undef, @sections) = @$d;
    $derived{$to} = 1;
    my %wanted = map { $_ => 1 } @sections;
    my $text = read_bytes("$src/$from");
    utf8::decode($text) or die "export: $from is not UTF-8\n";
    $text = strip_private($from, $text);
    my ($section, $fenced, %found, %body) = (undef, 0);
    for my $line (split /(?<=\n)/, $text) {
      $fenced = !$fenced if $line =~ /^\s*(?:```|~~~)/;
      if (!$fenced && $line =~ /^## ([0-9]+)\. /) { $section = $1; $found{$section} = 1 }
      elsif (!$fenced && $line =~ /^## /) { $section = undef }
      $body{$section} .= $line if defined $section && $wanted{$section};
    }
    my @missing = grep { !$found{$_} } @sections;
    die "export: $from has no section @missing\n" if @missing;
    my $head = read_bytes("$src/$heads/$to.head");
    utf8::decode($head) or die "export: $heads/$to.head is not UTF-8\n";
    my $doc = $head;
    for my $n (@sections) {
      (my $part = $body{$n}) =~ s/\n+\z/\n/;
      $doc .= "\n$part";
    }
    $doc = rewrite_citations($doc);
    utf8::encode($doc);
    write_bytes("$out/$to", $doc, 0644);
  }

  # The overlay goes last, so a public file replaces the private one at its path, a link`s included.
  my $overlay = "$src/$overlay_dir";
  my %overlaid;
  my @stack = ($overlay);
  while (my $dir = pop @stack) {
    opendir(my $dh, $dir) or next;
    for my $name (sort grep { $_ ne "." && $_ ne ".." } readdir $dh) {
      my $file = "$dir/$name";
      if (-l $file) { die "export: $overlay_dir/ holds a link, $file\n" }
      elsif (-d $file) { push @stack, $file }
      else {
        (my $rel = $file) =~ s{^\Q$overlay\E/}{};
        write_bytes("$out/$rel", read_bytes($file), (stat $file)[2]);
        $overlaid{$rel} = 1;
      }
    }
    closedir $dh;
  }

  # A link holds what the exported tree holds at its target, its private blocks removed and its
  # citations rewritten, with the target`s mode; it is copied once everything else is written so the
  # overlay`s file at the target is the one it holds. A derived document or the overlay`s file at the
  # link`s own path replaces it, as either replaces a file there.
  for my $link (@links) {
    my ($path, $target) = @$link;
    next if $overlaid{$path} || $derived{$path};
    write_bytes("$out/$path", read_bytes("$out/$target"), (stat "$out/$target")[2]);
    $copied++;
  }

  print STDERR "export: $copied files and the derived documents written to $out\n";
'
