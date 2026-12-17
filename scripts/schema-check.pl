#!/usr/bin/env perl
# Validates JSON documents against JSON Schema (2020-12) offline, with Perl's core modules only, for
# `make conventions` (spec/conventions/README.md, Schema samples).
#
#   scripts/schema-check.pl instance <schema>[#<pointer>] <document>
#       Validates one document. Prints each failure as <document>#<instance pointer>: <why>.
#   scripts/schema-check.pl samples --manifest-schema <schema> [--cover <folder>]... <manifest>...
#       Runs every schema-sample manifest given (a fixture manifest with a top-level "schema"; others
#       are skipped): checks it against the manifest schema, validates each case's input against the
#       schema it names, and compares the outcome with the case's expected one. Every schema a
#       manifest names needs a valid and an invalid case, and with --cover so does every
#       *.schema.json in that folder.
#
# Exit status: 0 when everything holds, 1 when a document or a sample fails, 2 for a usage error or a
# schema the checker can't use. It implements the keywords in %KEYWORDS and refuses a schema that
# uses any other, so no schema can rely on a rule that would go unchecked. `$ref` resolves as a path
# relative to the schema that holds it, with an optional JSON pointer fragment; nothing is fetched.
# Patterns are Perl regular expressions, with "$" given its ECMA-262 meaning (perl_pattern); keep them
# to the syntax ECMA-262 shares with Perl.
# scripts/schema-check-test.sh tests every keyword and every refusal.
use strict;
use warnings;
use feature 'unicode_strings';
use B ();
use JSON::PP ();

binmode STDOUT, ':encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

my $DIALECT = 'https://json-schema.org/draft/2020-12/schema';
my $MAX_DEPTH = 200;

# Each keyword the checker implements, and where its value holds subschemas: one schema, an array of
# schemas, a map of names to schemas, or none.
my %KEYWORDS = (
  '$schema' => '', '$comment' => '', '$defs' => 'map', '$ref' => '',
  title => '', description => '', default => '', examples => '', deprecated => '',
  allOf => 'array', anyOf => 'array', oneOf => 'array', not => 'schema',
  if => 'schema', then => 'schema', else => 'schema',
  properties => 'map', patternProperties => 'map', additionalProperties => 'schema',
  propertyNames => 'schema', items => 'schema',
  type => '', enum => '', const => '',
  minimum => '', maximum => '', exclusiveMinimum => '', exclusiveMaximum => '',
  minLength => '', maxLength => '', pattern => '',
  minItems => '', maxItems => '', uniqueItems => '',
  minProperties => '', maxProperties => '', required => '', dependentRequired => '',
);
my %TYPES = map { $_ => 1 } qw(null boolean object array number string integer);

# A schema problem stops the run with status 2.
package SchemaError { sub new { my ($class, $msg) = @_; bless { msg => $msg }, $class } }
sub schema_error { die SchemaError->new($_[0]) }

# Decoded JSON is copied into typed nodes as soon as it is read: arrays and objects stay Perl arrays
# and hashes, and every scalar is blessed into J::Str, J::Num, J::Bool or J::Null. Perl marks a
# scalar as a number or a string only until it is used the other way, so the type is taken once,
# here, before anything else touches the value.
sub typed {
  my ($v) = @_;
  my $r = ref $v;
  return [map { typed($_) } @$v] if $r eq 'ARRAY';
  return { map { ($_ => typed($v->{$_})) } keys %$v } if $r eq 'HASH';
  if (JSON::PP::is_bool($v)) { my $b = $v ? 1 : 0; return bless \$b, 'J::Bool' }
  if (!defined $v) { my $n; return bless \$n, 'J::Null' }
  # A number too large or too precise for a native one arrives as a Math::BigInt or Math::BigFloat;
  # without allow_bignum, JSON::PP would hand back a large integer's digits as a string.
  if ($r eq 'Math::BigInt' || $r eq 'Math::BigFloat') { my $x = 0 + $v->numify; return bless \$x, 'J::Num' }
  my $flags = B::svref_2object(\$v)->FLAGS;
  if ($flags & (B::SVp_IOK | B::SVp_NOK)) { my $x = 0 + $v; return bless \$x, 'J::Num' }
  my $s = "$v";
  return bless \$s, 'J::Str';
}

sub kind {
  my $r = ref $_[0];
  return 'array' if $r eq 'ARRAY';
  return 'object' if $r eq 'HASH';
  return 'boolean' if $r eq 'J::Bool';
  return 'null' if $r eq 'J::Null';
  return 'string' if $r eq 'J::Str';
  return 'number';
}

sub is_integer { ref $_[0] eq 'J::Num' && ${ $_[0] } == int(${ $_[0] }) }

sub equal {
  my ($x, $y) = @_;
  my $k = kind($x);
  return 0 if $k ne kind($y);
  return ${$x} == ${$y} ? 1 : 0 if $k eq 'number' || $k eq 'boolean';
  return ${$x} eq ${$y} ? 1 : 0 if $k eq 'string';
  return 1 if $k eq 'null';
  if ($k eq 'array') {
    return 0 if @$x != @$y;
    for my $i (0 .. $#$x) { return 0 unless equal($x->[$i], $y->[$i]) }
    return 1;
  }
  return 0 if keys %$x != keys %$y;
  for my $key (keys %$x) { return 0 unless exists $y->{$key} && equal($x->{$key}, $y->{$key}) }
  return 1;
}

sub plain {
  my ($n) = @_;
  my $k = kind($n);
  return [map { plain($_) } @$n] if $k eq 'array';
  return { map { ($_ => plain($n->{$_})) } keys %$n } if $k eq 'object';
  return $$n ? JSON::PP::true : JSON::PP::false if $k eq 'boolean';
  return ${$n};
}

sub show { JSON::PP->new->canonical->allow_nonref->encode(plain($_[0])) }

sub escape_token { my ($t) = @_; $t =~ s/~/~0/g; $t =~ s{/}{~1}g; return $t }
sub pointer { join '', map { '/' . escape_token($_) } @_ }

sub resolve_pointer {
  my ($node, $ptr) = @_;
  return $node if $ptr eq '';
  return undef unless $ptr =~ m{^/};
  for my $tok (split m{/}, substr($ptr, 1), -1) {
    $tok =~ s/~1/\//g;
    $tok =~ s/~0/~/g;
    if (ref $node eq 'HASH') {
      return undef unless exists $node->{$tok};
      $node = $node->{$tok};
    } elsif (ref $node eq 'ARRAY') {
      return undef unless $tok =~ /^(?:0|[1-9][0-9]*)$/ && $tok < @$node;
      $node = $node->[$tok];
    } else {
      return undef;
    }
  }
  return $node;
}

# Paths are kept as given, with "." and "dir/.." segments folded, so messages name files the way
# the caller does.
sub normalize {
  my ($path) = @_;
  my $abs = $path =~ m{^/};
  my @out;
  for my $part (split m{/+}, $path) {
    next if $part eq '' || $part eq '.';
    if ($part eq '..' && @out && $out[-1] ne '..') { pop @out; next }
    push @out, $part;
  }
  return ($abs ? '/' : '') . join('/', @out);
}

sub dir_of { my ($path) = @_; return $path =~ m{^(.*)/[^/]*$} ? ($1 eq '' ? '/' : $1) : '.' }

sub read_json {
  my ($path) = @_;
  open(my $fh, '<:raw', $path) or return (undef, "$path: cannot be read: $!");
  local $/;
  my $bytes = <$fh>;
  close $fh;
  my $data = eval { JSON::PP->new->utf8->allow_nonref->allow_bignum->decode($bytes // '') };
  if (!defined $data && $@) {
    (my $why = $@) =~ s/ at \S+ line \d+\.?\n?$//;
    chomp $why;
    return (undef, "$path: not valid JSON: $why");
  }
  return (typed($data), undef);
}

my %docs;

sub load_schema {
  my ($path) = @_;
  $path = normalize($path);
  return $docs{$path} if $docs{$path};
  my ($doc, $err) = read_json($path);
  schema_error($err) if $err;
  schema_error("$path: a schema document is a JSON object") unless ref $doc eq 'HASH';
  my $dialect = $doc->{'$schema'};
  schema_error("$path: declare \"\$schema\": \"$DIALECT\"")
    unless ref $dialect eq 'J::Str' && $$dialect eq $DIALECT;
  $docs{$path} = $doc;
  check_schema($path, $doc, '');
  return $doc;
}

sub string_list {
  my ($v) = @_;
  return 0 unless ref $v eq 'ARRAY';
  for (@$v) { return 0 unless ref $_ eq 'J::Str' }
  return 1;
}

# ECMA-262's "$" (without the m flag) matches only at the end of the input, while Perl's also matches
# before a final newline, so "^[a-z]+$" would accept "abc\n". Outside a character class, "$" becomes
# "\z".
sub perl_pattern {
  my ($text) = @_;
  my ($out, $class) = ('', 0);
  while ($text =~ /\G(\\.|.)/gs) {
    my $t = $1;
    if ($t eq '[' && !$class) { $class = 1 }
    elsif ($t eq ']' && $class) { $class = 0 }
    elsif ($t eq '$' && !$class) { $t = '\z' }
    $out .= $t;
  }
  return $out;
}

sub compile_pattern {
  my ($where, $text) = @_;
  my $perl = perl_pattern($text);
  my $re = eval { qr/$perl/ };
  schema_error("$where: the pattern \"$text\" does not compile: $@") unless defined $re;
  return $re;
}

# Every keyword of every subschema is one the checker implements, every value has the shape the
# checker reads, and every $ref resolves, whether or not a document ever reaches it.
sub check_schema {
  my ($file, $s, $at) = @_;
  return if ref $s eq 'J::Bool';
  my $where = "$file#$at";
  schema_error("$where: a schema is a JSON object or a boolean") unless ref $s eq 'HASH';
  for my $key (sort keys %$s) {
    schema_error("$where: the keyword \"$key\" is not one scripts/schema-check.pl implements; use those it lists, or add it there with tests")
      unless exists $KEYWORDS{$key};
    my $how = $KEYWORDS{$key};
    my $v = $s->{$key};
    my $p = "$at/" . escape_token($key);
    if ($how eq 'schema') {
      check_schema($file, $v, $p);
    } elsif ($how eq 'array') {
      schema_error("$file#$p: write a non-empty array of schemas") unless ref $v eq 'ARRAY' && @$v;
      check_schema($file, $v->[$_], "$p/$_") for 0 .. $#$v;
    } elsif ($how eq 'map') {
      schema_error("$file#$p: write an object of schemas") unless ref $v eq 'HASH';
      check_schema($file, $v->{$_}, "$p/" . escape_token($_)) for sort keys %$v;
    }
  }
  if (exists $s->{type}) {
    my $t = $s->{type};
    my @types = ref $t eq 'ARRAY' ? @$t : ($t);
    for (@types) {
      schema_error("$where: \"type\" names JSON types: " . join(', ', sort keys %TYPES))
        unless ref $_ eq 'J::Str' && $TYPES{$$_};
    }
  }
  schema_error("$where: \"enum\" is a non-empty array") if exists $s->{enum} && !(ref $s->{enum} eq 'ARRAY' && @{ $s->{enum} });
  for my $key (qw(minimum maximum exclusiveMinimum exclusiveMaximum)) {
    schema_error("$where: \"$key\" is a number") if exists $s->{$key} && ref $s->{$key} ne 'J::Num';
  }
  for my $key (qw(minLength maxLength minItems maxItems minProperties maxProperties)) {
    schema_error("$where: \"$key\" is an integer of at least 0")
      if exists $s->{$key} && !(is_integer($s->{$key}) && ${ $s->{$key} } >= 0);
  }
  schema_error("$where: \"uniqueItems\" is a boolean") if exists $s->{uniqueItems} && ref $s->{uniqueItems} ne 'J::Bool';
  schema_error("$where: \"required\" is an array of member names") if exists $s->{required} && !string_list($s->{required});
  if (exists $s->{dependentRequired}) {
    my $d = $s->{dependentRequired};
    schema_error("$where: \"dependentRequired\" maps member names to arrays of member names")
      unless ref $d eq 'HASH' && !grep { !string_list($d->{$_}) } keys %$d;
  }
  if (exists $s->{pattern}) {
    schema_error("$where: \"pattern\" is a string") unless ref $s->{pattern} eq 'J::Str';
    compile_pattern($where, ${ $s->{pattern} });
  }
  compile_pattern($where, $_) for keys %{ $s->{patternProperties} || {} };
  if (exists $s->{'$ref'}) {
    my $ref = $s->{'$ref'};
    schema_error("$where: \"\$ref\" is a string") unless ref $ref eq 'J::Str';
    resolve_ref($file, $$ref, $where);
  }
}

sub resolve_ref {
  my ($file, $ref, $where) = @_;
  schema_error("$where: \"\$ref\": \"$ref\" names a URI; refer to a file by its path relative to this schema, since nothing is fetched")
    if $ref =~ m{^[A-Za-z][A-Za-z0-9+.-]*:};
  my ($path, $frag) = $ref =~ /^([^#]*)(?:#(.*))?$/s;
  $frag //= '';
  $frag =~ s/%([0-9A-Fa-f]{2})/chr(hex $1)/ge;
  schema_error("$where: \"\$ref\": \"$ref\": write the fragment as a JSON pointer") if $frag ne '' && $frag !~ m{^/};
  my $target_file = $path eq '' ? $file : normalize(dir_of($file) . "/$path");
  my $doc = load_schema($target_file);
  my $target = resolve_pointer($doc, $frag);
  schema_error("$where: \"\$ref\": \"$ref\" names nothing in $target_file") unless defined $target;
  return ($target, $target_file);
}

my %pattern_cache;
sub matches {
  my ($text, $re) = @_;
  my $compiled = $pattern_cache{$re} //= do { my $perl = perl_pattern($re); qr/$perl/ };
  return $text =~ $compiled;
}

# Appends [pointer, why] for each failure to @$errs. Failures inside anyOf, oneOf, not and if are
# summarised at the location of that keyword, so a sample's expected pointer never matches a branch
# that was only tried.
sub validate {
  my ($s, $inst, $file, $path, $errs, $depth) = @_;
  schema_error("$file: \$ref nesting deeper than $MAX_DEPTH; is a schema referring to itself?") if $depth > $MAX_DEPTH;
  my $at = pointer(@$path);
  if (ref $s eq 'J::Bool') {
    push @$errs, [$at, 'no value is allowed here'] unless $$s;
    return;
  }
  my $k = kind($inst);
  if (exists $s->{'$ref'}) {
    my ($target, $target_file) = resolve_ref($file, ${ $s->{'$ref'} }, "$file");
    validate($target, $inst, $target_file, $path, $errs, $depth + 1);
  }
  if (exists $s->{type}) {
    my @types = map { $$_ } (ref $s->{type} eq 'ARRAY' ? @{ $s->{type} } : ($s->{type}));
    my $ok = grep { $_ eq $k || ($_ eq 'integer' && is_integer($inst)) } @types;
    push @$errs, [$at, "is $k; the schema wants " . join(' or ', @types)] unless $ok;
  }
  if (exists $s->{const} && !equal($inst, $s->{const})) {
    push @$errs, [$at, 'must be ' . show($s->{const})];
  }
  if (exists $s->{enum} && !grep { equal($inst, $_) } @{ $s->{enum} }) {
    push @$errs, [$at, 'must be one of ' . join(', ', map { show($_) } @{ $s->{enum} })];
  }
  if ($k eq 'number') {
    my $n = $$inst;
    push @$errs, [$at, "is below the minimum ${ $s->{minimum} }"] if exists $s->{minimum} && $n < ${ $s->{minimum} };
    push @$errs, [$at, "is above the maximum ${ $s->{maximum} }"] if exists $s->{maximum} && $n > ${ $s->{maximum} };
    push @$errs, [$at, "must be above ${ $s->{exclusiveMinimum} }"]
      if exists $s->{exclusiveMinimum} && $n <= ${ $s->{exclusiveMinimum} };
    push @$errs, [$at, "must be below ${ $s->{exclusiveMaximum} }"]
      if exists $s->{exclusiveMaximum} && $n >= ${ $s->{exclusiveMaximum} };
  }
  if ($k eq 'string') {
    my $len = length $$inst;
    push @$errs, [$at, "is shorter than ${ $s->{minLength} } characters"] if exists $s->{minLength} && $len < ${ $s->{minLength} };
    push @$errs, [$at, "is longer than ${ $s->{maxLength} } characters"] if exists $s->{maxLength} && $len > ${ $s->{maxLength} };
    push @$errs, [$at, "does not match the pattern ${ $s->{pattern} }"]
      if exists $s->{pattern} && !matches($$inst, ${ $s->{pattern} });
  }
  if ($k eq 'array') {
    my $n = @$inst;
    push @$errs, [$at, "has fewer than ${ $s->{minItems} } items"] if exists $s->{minItems} && $n < ${ $s->{minItems} };
    push @$errs, [$at, "has more than ${ $s->{maxItems} } items"] if exists $s->{maxItems} && $n > ${ $s->{maxItems} };
    if (exists $s->{uniqueItems} && ${ $s->{uniqueItems} }) {
      OUTER: for my $i (0 .. $n - 1) {
        for my $j ($i + 1 .. $n - 1) {
          if (equal($inst->[$i], $inst->[$j])) { push @$errs, [pointer(@$path, $j), "repeats item $i"]; last OUTER }
        }
      }
    }
    if (exists $s->{items}) {
      validate($s->{items}, $inst->[$_], $file, [@$path, $_], $errs, $depth + 1) for 0 .. $n - 1;
    }
  }
  if ($k eq 'object') {
    my $n = keys %$inst;
    for my $name (map { $$_ } @{ $s->{required} || [] }) {
      push @$errs, [$at, "lacks the required member \"$name\""] unless exists $inst->{$name};
    }
    push @$errs, [$at, "has fewer than ${ $s->{minProperties} } members"] if exists $s->{minProperties} && $n < ${ $s->{minProperties} };
    push @$errs, [$at, "has more than ${ $s->{maxProperties} } members"] if exists $s->{maxProperties} && $n > ${ $s->{maxProperties} };
    for my $name (sort keys %{ $s->{dependentRequired} || {} }) {
      next unless exists $inst->{$name};
      for my $needed (map { $$_ } @{ $s->{dependentRequired}{$name} }) {
        push @$errs, [$at, "has \"$name\" without \"$needed\""] unless exists $inst->{$needed};
      }
    }
    my $props = $s->{properties} || {};
    my $patterns = $s->{patternProperties} || {};
    for my $name (sort keys %$inst) {
      my $member = [@$path, $name];
      if (exists $s->{propertyNames}) {
        my $key = $name;
        validate($s->{propertyNames}, bless(\$key, 'J::Str'), $file, $member, $errs, $depth + 1);
      }
      my $known = 0;
      if (exists $props->{$name}) {
        $known = 1;
        validate($props->{$name}, $inst->{$name}, $file, $member, $errs, $depth + 1);
      }
      for my $re (sort keys %$patterns) {
        next unless matches($name, $re);
        $known = 1;
        validate($patterns->{$re}, $inst->{$name}, $file, $member, $errs, $depth + 1);
      }
      next if $known || !exists $s->{additionalProperties};
      my $extra = $s->{additionalProperties};
      if (ref $extra eq 'J::Bool' && !$$extra) {
        push @$errs, [pointer(@$member), 'is not a member the schema allows here'];
      } else {
        validate($extra, $inst->{$name}, $file, $member, $errs, $depth + 1);
      }
    }
  }
  validate($_, $inst, $file, $path, $errs, $depth + 1) for @{ $s->{allOf} || [] };
  for my $keyword (qw(anyOf oneOf)) {
    next unless exists $s->{$keyword};
    my (@passed, $closest);
    for my $branch (@{ $s->{$keyword} }) {
      my @sub;
      validate($branch, $inst, $file, $path, \@sub, $depth + 1);
      if (!@sub) { push @passed, 1; next }
      $closest = \@sub if !$closest || @sub < @$closest;
    }
    if (!@passed) {
      my ($p, $why) = @{ $closest->[0] };
      push @$errs, [$at, "matches none of the $keyword alternatives; the closest fails at \"$p\": $why"];
    } elsif ($keyword eq 'oneOf' && @passed > 1) {
      push @$errs, [$at, 'matches more than one of the oneOf alternatives'];
    }
  }
  if (exists $s->{not}) {
    my @sub;
    validate($s->{not}, $inst, $file, $path, \@sub, $depth + 1);
    push @$errs, [$at, 'matches a schema it must not match'] unless @sub;
  }
  if (exists $s->{if}) {
    my @sub;
    validate($s->{if}, $inst, $file, $path, \@sub, $depth + 1);
    my $branch = @sub ? $s->{else} : $s->{then};
    validate($branch, $inst, $file, $path, $errs, $depth + 1) if defined $branch;
  }
}

sub target_of {
  my ($ref, $base) = @_;
  my ($path, $frag) = $ref =~ /^([^#]*)(?:#(.*))?$/s;
  $frag //= '';
  my $file = normalize(($base eq '.' ? '' : "$base/") . $path);
  my $doc = load_schema($file);
  my $node = resolve_pointer($doc, $frag);
  schema_error("\"$ref\" names nothing in $file") unless defined $node;
  return ($node, $file, $frag eq '' ? $file : "$file#$frag");
}

sub run_instance {
  my ($schema_ref, $document) = @_;
  my ($schema, $file) = target_of($schema_ref, '.');
  my ($inst, $err) = read_json($document);
  if ($err) { print STDERR "$err\n"; return 1 }
  my @errs;
  validate($schema, $inst, $file, [], \@errs, 0);
  print STDERR "$document#$_->[0]: $_->[1]\n" for @errs;
  return @errs ? 1 : 0;
}

sub run_samples {
  my ($manifest_schema, $cover, @manifests) = @_;
  my $bad = 0;
  my ($mschema, $mfile) = target_of($manifest_schema, '.');
  my (%outcomes, %files_named);
  for my $manifest (@manifests) {
    my ($doc, $err) = read_json($manifest);
    if ($err) { print STDERR "$err\n"; $bad = 1; next }
    next unless ref $doc eq 'HASH' && exists $doc->{schema};
    my @errs;
    validate($mschema, $doc, $mfile, [], \@errs, 0);
    if (@errs) {
      print STDERR "$manifest#$_->[0]: $_->[1] ($manifest_schema)\n" for @errs;
      $bad = 1;
      next;
    }
    my ($schema, $file, $target) = eval { target_of(${ $doc->{schema} }, dir_of($manifest)) };
    if (!defined $schema) {
      my $why = ref $@ eq 'SchemaError' ? $@->{msg} : $@;
      print STDERR "$manifest: the schema it names can't be used: $why\n";
      $bad = 1;
      next;
    }
    $files_named{$file} = 1;
    $outcomes{$target} //= { valid => 0, invalid => 0 };
    my %names;
    for my $case (@{ $doc->{cases} }) {
      my $name = ${ $case->{name} };
      if ($names{$name}++) { print STDERR "$manifest: two cases are named \"$name\"\n"; $bad = 1 }
      my $expect_valid = ${ $case->{expected}{valid} };
      $outcomes{$target}{ $expect_valid ? 'valid' : 'invalid' }++;
      my @got;
      validate($schema, $case->{input}{json}, $file, [], \@got, 0);
      my $where = "$manifest: case \"$name\"";
      if ($expect_valid) {
        next unless @got;
        print STDERR "$where should be valid, but fails at \"$_->[0]\": $_->[1]\n" for @got;
        $bad = 1;
        next;
      }
      my $want = ${ $case->{expected}{pointer} };
      next if grep { $_->[0] eq $want } @got;
      $bad = 1;
      if (!@got) { print STDERR "$where should fail at \"$want\", but the sample is valid\n"; next }
      print STDERR "$where should fail at \"$want\", but fails at \"$_->[0]\": $_->[1]\n" for @got;
    }
  }
  for my $target (sort keys %outcomes) {
    for my $outcome (qw(valid invalid)) {
      next if $outcomes{$target}{$outcome};
      print STDERR "$target: has no $outcome sample; every schema a manifest names has a valid and an invalid case\n";
      $bad = 1;
    }
  }
  for my $dir (@$cover) {
    opendir(my $dh, $dir) or do { print STDERR "$dir: cannot be read: $!\n"; $bad = 1; next };
    for my $name (sort(grep { /\.schema\.json$/ } readdir $dh)) {
      my $file = normalize("$dir/$name");
      next if $files_named{$file};
      print STDERR "$file: has no schema samples; add a manifest under fixtures/ with a valid and an invalid case\n";
      $bad = 1;
    }
    closedir $dh;
  }
  return $bad;
}

sub usage {
  print STDERR "usage: scripts/schema-check.pl instance <schema>[#<pointer>] <document>\n",
    "       scripts/schema-check.pl samples --manifest-schema <schema> [--cover <folder>]... <manifest>...\n";
  exit 2;
}

my $status = eval {
  my $mode = shift @ARGV // usage();
  if ($mode eq 'instance') {
    usage() unless @ARGV == 2;
    run_instance(@ARGV);
  } elsif ($mode eq 'samples') {
    my ($manifest_schema, @cover);
    while (@ARGV && $ARGV[0] =~ /^--/) {
      my $opt = shift @ARGV;
      my $val = shift @ARGV // usage();
      if ($opt eq '--manifest-schema') { $manifest_schema = $val }
      elsif ($opt eq '--cover') { push @cover, $val }
      else { usage() }
    }
    usage() unless defined $manifest_schema;
    run_samples($manifest_schema, \@cover, @ARGV);
  } else {
    usage();
  }
};
if (!defined $status) {
  my $why = ref $@ eq 'SchemaError' ? $@->{msg} : $@;
  chomp $why;
  print STDERR "$why\n";
  exit 2;
}
exit($status ? 1 : 0);
