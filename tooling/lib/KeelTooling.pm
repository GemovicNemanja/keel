# The Perl every script under tooling/ shares: the product file, the state register, path patterns,
# the conventions rule file and the vendored hash list. Perl's core modules only, so a consumer needs
# nothing installed.
#
# The product file's shape has its one home in spec/update/product.schema.json, and the state
# register's in spec/state-register/state-register.schema.json; product() and state_register()
# refuse what those schemas refuse, which the tooling's tests prove on each schema's own samples.
package KeelTooling;

use strict;
use warnings;
use B ();
use Digest::SHA ();
use File::Find ();
use JSON::PP ();

sub read_bytes {
  my ($file) = @_;
  open(my $fh, "<:raw", $file) or return undef;
  local $/;
  my $bytes = <$fh>;
  close $fh;
  return $bytes // "";
}

# The product file: the one *.keel.json at the root. Dies with a message naming the file and the fix.
sub product_file {
  my ($root) = @_;
  opendir(my $dh, $root) or die "keel: cannot read the folder $root\n";
  my @found = sort grep { /\.keel\.json$/ && -f "$root/$_" } readdir $dh;
  closedir $dh;
  die "keel: no product file; the repository root holds one <name>.keel.json (spec/update/README.md)\n" unless @found;
  die "keel: the repository root holds " . scalar(@found) . " product files (@found); keep one\n" if @found > 1;
  return $found[0];
}

# The schema's patterns. ECMA-262's "$" is written "\z", since Perl's "$" also matches before a
# final newline and would accept a value the schema refuses.
my $PATH = qr{^(?!/)(?!.*(?:^|/)\.\.?(?:/|\z))\S+\z};
my $FOLDER = qr{^(?!/)(?!.*(?:^|/)\.\.?(?:/|\z))\S*[^/\s]/\z};
my $BRANCH = qr/^[a-z0-9]+(?:[._-][a-z0-9]+)*\z/;
my $NAME = qr/^[A-Z][A-Za-z0-9]*\z/;

# A value against a hand-coded shape. $doc names the document and its schema in every refusal.
sub _shape {
  my ($value, $where, $spec, $doc) = @_;
  my $kind = $spec->{kind};
  my $at = $where eq "" ? "" : " at $where";
  my $fail = sub { die "keel: $doc->{what}$at: $_[0] ($doc->{schema})\n" };
  if ($kind eq "object") {
    $fail->("write an object") unless ref $value eq "HASH";
    for my $key (@{ $spec->{required} || [] }) { $fail->("needs \"$key\"") unless exists $value->{$key} }
    for my $key (sort keys %$value) {
      my $member = $spec->{members}{$key} or $fail->("\"$key\" is not a key of the format");
      _shape($value->{$key}, "$where/$key", $member, $doc);
    }
  } elsif ($kind eq "map") {
    $fail->("write an object") unless ref $value eq "HASH";
    for my $key (sort keys %$value) {
      $fail->("\"$key\" is not $spec->{what}") unless $key =~ $spec->{keys};
      _shape($value->{$key}, "$where/$key", $spec->{values}, $doc);
    }
  } elsif ($kind eq "array") {
    $fail->("write an array") unless ref $value eq "ARRAY";
    $fail->("list at least $spec->{min} item" . ($spec->{min} == 1 ? "" : "s")) if $spec->{min} && @$value < $spec->{min};
    my %seen;
    for my $i (0 .. $#$value) {
      _shape($value->[$i], "$where/$i", $spec->{items}, $doc);
      next unless $spec->{unique};
      my $key = JSON::PP->new->canonical->allow_nonref->encode($value->[$i]);
      $fail->("lists the same value twice") if $seen{$key}++;
    }
  } elsif ($kind eq "const") {
    my $json = defined $value ? JSON::PP->new->allow_nonref->encode($value) : "";
    $fail->("write $spec->{value}") unless $json eq "$spec->{value}";
  } else {
    # A JSON number decodes to a scalar Perl also reads as a string; its flags, read before anything
    # else uses the value, tell the two apart.
    my $number = defined $value && !ref $value && (B::svref_2object(\$value)->FLAGS & (B::SVp_IOK | B::SVp_NOK));
    $fail->("write a string") unless defined $value && !ref $value && !JSON::PP::is_bool($value) && !$number;
    if (defined $spec->{pattern} && $value !~ $spec->{pattern}) { $fail->("\"$value\" is not $spec->{what}") }
    if (defined $spec->{max} && length($value) > $spec->{max}) { $fail->("longer than $spec->{max} characters") }
    if ($spec->{min} && length($value) < $spec->{min}) { $fail->("is empty") }
  }
}

sub _string { my ($pattern, $what, $max) = @_; return { kind => "string", pattern => $pattern, what => $what, max => $max } }

my $FORMAT = {
  kind => "object",
  required => [qw(formatVersion name repository)],
  members => {
    '$schema' => { kind => "string" },
    formatVersion => { kind => "const", value => 1 },
    name => _string($NAME, "a capitalized name of letters and digits", 40),
    repository => {
      kind => "object",
      required => [qw(account branches rules)],
      members => {
        account => _string(qr/^[A-Za-z0-9](?:-?[A-Za-z0-9])*\z/, "a GitHub login", 39),
        branches => {
          kind => "object",
          required => ["protected"],
          members => {
            protected => _string($BRANCH, "a branch name", 64),
            integration => _string($BRANCH, "a branch name", 64),
          },
        },
        rules => _string($PATH, "a path inside the repository"),
      },
    },
    public => {
      kind => "object",
      required => [qw(manifest mirror)],
      members => {
        manifest => _string($PATH, "a path inside the repository"),
        heads => _string($PATH, "a path inside the repository"),
        overlay => _string($PATH, "a path inside the repository"),
        mirror => _string(qr{^(?:https://|git\@|ssh://|file://|/)\S+\z}, "a git URL"),
        issues => _string(qr{^https://\S+/issues\z}, "an issue URL prefix ending in /issues"),
        otherRepositories => { kind => "array", unique => 1, items => _string($NAME, "a capitalized name") },
        unlinked => { kind => "array", unique => 1, items => _string($FOLDER, "a folder ending in /") },
        mentions => {
          kind => "array",
          items => {
            kind => "object",
            required => ["pattern"],
            members => {
              pattern => { kind => "string", min => 1 },
              allowedIn => { kind => "array", items => _string($FOLDER, "a folder ending in /") },
            },
          },
        },
        words => { kind => "array", items => { kind => "string", min => 1 } },
        emailDomains => { kind => "array", unique => 1, items => _string(qr/^[a-z0-9-]+(?:\.[a-z0-9-]+)+\z/, "a domain") },
        records => _string($FOLDER, "a folder ending in /"),
        changelog => _string($PATH, "a path inside the repository"),
        gitleaks => _string($PATH, "a path inside the repository"),
        trailer => _string(qr/^[A-Z][A-Za-z0-9]*(?:-[A-Z][A-Za-z0-9]*)*\z/, "capitalized words joined by hyphens"),
        author => {
          kind => "object",
          required => [qw(name email)],
          members => {
            name => { kind => "string", min => 1 },
            email => _string(qr/^[^\@\s]+\@[^\@\s]+\z/, "an email address"),
          },
        },
      },
    },
  },
};

# The product file at the root, checked, with every default the schema describes filled in.
sub product {
  my ($root) = @_;
  my $file = product_file($root);
  my $bytes = read_bytes("$root/$file") // die "keel: cannot read $file\n";
  my $data = eval { JSON::PP->new->utf8->decode($bytes) } or die "keel: $file is not valid JSON\n";
  _shape($data, "", $FORMAT, { what => "the product file", schema => "spec/update/product.schema.json" });
  if (my $public = $data->{public}) {
    (my $folder = $public->{manifest}) =~ s{/?[^/]+$}{};
    $public->{heads} //= $folder eq "" ? "." : $folder;
    $public->{overlay} //= "public";
    $public->{trailer} //= "$data->{name}-Release";
    $public->{$_} //= [] for qw(otherRepositories unlinked mentions words emailDomains);
  }
  $data->{file} = $file;
  return $data;
}

my $CLASSES = qr/^(?:rebuildable|disposable|authoritative)\z/;
my $REGISTER_NAME = _string(qr/^[a-z0-9]+(?:[ .-][a-z0-9]+)*\z/, "lowercase words joined by single spaces, dots or hyphens", 64);
my $WHERE = _string(qr{^<[a-z][a-z0-9-]*>(?:/(?!\.\.?(?:/|\z))[^/]+)*\z}, "<place> and path parts without . or ..");
my $REPO_PATH = _string($PATH, "a path inside the repository");
my $TEXT = { kind => "string", min => 1 };
my $WRITERS = { kind => "array", unique => 1, items => $REPO_PATH };
my $REGISTER = {
  kind => "object",
  required => [qw(formatVersion allowedClasses places entries)],
  members => {
    '$schema' => { kind => "string" },
    formatVersion => { kind => "const", value => 1 },
    allowedClasses => { kind => "array", min => 1, unique => 1, items => _string($CLASSES, "a class") },
    places => { kind => "map", keys => qr/^[a-z][a-z0-9-]*\z/, what => "a place name of lowercase letters, digits and hyphens", values => $TEXT },
    entries => {
      kind => "array",
      items => {
        kind => "object",
        required => [qw(name where class reason altered onLoss record writers)],
        members => {
          name => $REGISTER_NAME,
          where => $WHERE,
          class => _string($CLASSES, "a class"),
          reason => { kind => "array", min => 1, unique => 1, items => _string(qr/^(?:cache|bookkeeping|trust|secret|history)\z/, "a reason") },
          altered => _string(qr/^(?:rebuilt|detected: \S.*|not detected: \S.*)\z/, "rebuilt, detected: <what happens> or not detected: <the section that accepts it>"),
          onLoss => $TEXT,
          record => $REPO_PATH,
          spec => $REPO_PATH,
          writers => $WRITERS,
        },
      },
    },
    elsewhere => {
      kind => "array",
      items => {
        kind => "object",
        required => [qw(name where what backup uninstall record writers)],
        members => { name => $REGISTER_NAME, where => $WHERE, what => $TEXT, backup => $TEXT, uninstall => $TEXT, record => $REPO_PATH, writers => $WRITERS },
      },
    },
    system => {
      kind => "array",
      items => {
        kind => "object",
        required => [qw(name what uninstall record writers)],
        members => { name => $REGISTER_NAME, what => $TEXT, uninstall => $TEXT, record => $REPO_PATH, writers => $WRITERS },
      },
    },
  },
};

# A state register, checked against its schema. Dies with a message naming the file, the pointer and
# the fix.
sub state_register {
  my ($file) = @_;
  my $bytes = read_bytes($file) // die "keel: the state register $file is missing\n";
  my $data = eval { JSON::PP->new->utf8->decode($bytes) } or die "keel: $file is not valid JSON\n";
  my $doc = { what => $file, schema => "spec/state-register/state-register.schema.json" };
  _shape($data, "", $REGISTER, $doc);
  # The schema's if/then: an authoritative entry is kept only for trust, a secret or history.
  for my $i (0 .. $#{ $data->{entries} }) {
    my $entry = $data->{entries}[$i];
    next unless $entry->{class} eq "authoritative";
    for my $j (0 .. $#{ $entry->{reason} }) {
      my $reason = $entry->{reason}[$j];
      next if $reason =~ /^(?:trust|secret|history)\z/;
      die "keel: $file at /entries/$i/reason/$j: an authoritative entry's reasons are trust, secret or history, not $reason ($doc->{schema})\n";
    }
  }
  return $data;
}

# A dotted key's value: a string, a list, or undef when the key is absent.
sub value {
  my ($data, $key) = @_;
  my $node = $data;
  for my $part (split /\./, $key) {
    return undef unless ref $node eq "HASH" && exists $node->{$part};
    $node = $node->{$part};
  }
  return $node;
}

# A path relative to the root with "." and ".." resolved by its parts, without a leading or doubled
# "/"; undef when it climbs above the root.
sub normalize_path {
  my ($path) = @_;
  my @parts;
  for my $part (split m{/}, $path) {
    next if $part eq "" || $part eq ".";
    if ($part eq "..") { return undef unless @parts; pop @parts } else { push @parts, $part }
  }
  return join "/", @parts;
}

# A path pattern as a regular expression: "dir/" is everything under dir, "**/name" a file of that
# name anywhere, and otherwise * matches within one path part, ** across parts and ? one character.
sub pattern {
  my ($glob) = @_;
  return qr/^\Q$glob\E/ if $glob =~ m{/$} && $glob !~ /[*?]/;
  my $re = "";
  my $rest = $glob;
  while (length $rest) {
    if ($rest =~ s{^\*\*/}{}) { $re .= "(?:.*/)?" }
    elsif ($rest =~ s{^\*\*}{}) { $re .= ".*" }
    elsif ($rest =~ s{^\*}{}) { $re .= "[^/]*" }
    elsif ($rest =~ s{^\?}{}) { $re .= "[^/]" }
    else { $rest =~ s{^(.)}{}s; $re .= quotemeta $1 }
  }
  $re .= "(?:/.*)?" if $glob =~ m{/$};
  return qr/^$re$/;
}

# A selector from "<pattern>... [! <pattern>...]": the paths one of the first patterns matches and
# none of the second.
sub selector {
  my (@args) = @_;
  my (@in, @out, $target);
  $target = \@in;
  for my $arg (@args) {
    if ($arg eq "!") { $target = \@out; next }
    push @$target, pattern($arg);
  }
  return sub {
    my ($path) = @_;
    return 0 unless grep { $path =~ $_ } @in;
    return !grep { $path =~ $_ } @out;
  };
}

# The conventions rule file: each line a verb and its arguments, "#" starting a comment. Arguments
# are split on spaces; one that starts with ' runs to the closing ' and keeps its spaces.
sub rules {
  my ($file) = @_;
  my $bytes = read_bytes($file) // die "keel: cannot read the rule file $file\n";
  my (@rules, $n);
  for my $line (split /\n/, $bytes) {
    $n++;
    next if $line =~ /^\s*(?:#|$)/;
    my @args;
    my $rest = $line;
    while ($rest =~ s/^\s*(?:'([^']*)'|(\S+))//) { push @args, defined $1 ? $1 : $2 }
    die "keel: $file:$n: an unclosed quote\n" if $rest =~ /\S/;
    push @rules, { verb => shift @args, args => \@args, where => "$file:$n" };
  }
  return \@rules;
}

# The plan identifier pattern of a rule file's ids line, or undef.
sub ids {
  my ($rules) = @_;
  my @ids = grep { $_->{verb} eq "ids" } @$rules;
  return undef unless @ids;
  return $ids[-1]{args}[0];
}

sub sha256 { return Digest::SHA->new(256)->add(read_bytes($_[0]) // "")->hexdigest }

# Every file under a vendored folder but SHA256SUMS, sorted, relative to the folder.
sub vendored_files {
  my ($dir) = @_;
  my @files;
  File::Find::find({ no_chdir => 1, wanted => sub {
    return if -d $File::Find::name;
    (my $rel = $File::Find::name) =~ s{^\Q$dir\E/}{};
    push @files, $rel unless $rel eq "SHA256SUMS";
  } }, $dir);
  return sort @files;
}

# The hash list sync.sh writes: "<sha-256>  <path>" for every vendored file, sorted by path.
sub hash_list {
  my ($dir) = @_;
  return join "", map { sha256("$dir/$_") . "  $_\n" } vendored_files($dir);
}

# What differs between a vendored folder and its hash list, one sentence each; empty when nothing.
sub vendored_problems {
  my ($dir) = @_;
  my $list = read_bytes("$dir/SHA256SUMS");
  return ("$dir/SHA256SUMS is missing; vendor the tooling again with sync.sh") unless defined $list;
  my (%listed, @problems);
  my $n = 0;
  for my $line (split /\n/, $list) {
    $n++;
    my ($hash, $path) = $line =~ /^([0-9a-f]{64})  (\S.*)$/;
    if (!defined $path) { push @problems, "$dir/SHA256SUMS:$n: write <sha-256><two spaces><path>"; next }
    $listed{$path} = 1;
    if (!-f "$dir/$path" || -l "$dir/$path") { push @problems, "$dir/$path is missing" }
    elsif (sha256("$dir/$path") ne $hash) { push @problems, "$dir/$path differs from the vendored copy" }
  }
  push @problems, "$dir/$_ is not in the vendored copy" for grep { !$listed{$_} } vendored_files($dir);
  return @problems;
}

1;
