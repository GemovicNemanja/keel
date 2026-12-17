#!/usr/bin/env bash
# Tests scripts/schema-check.pl (`make test-scripts`, part of `make test`): every keyword it
# implements, accepting and refusing, the failure pointers samples rely on, every refusal of a schema
# it can't use, and the samples mode's checks. Everything is written under a temporary folder.
set -euo pipefail
export LC_ALL=C

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/schema-check.pl"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/keel-schema-check-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

failures=0
cases=0
fail() { echo "schema-check-test: FAIL $*" >&2; failures=$((failures + 1)); }
DIALECT='"$schema": "https://json-schema.org/draft/2020-12/schema"'

# schema <body>: writes s.schema.json, an object holding the dialect and <body>.
schema() { printf '{%s, %s}\n' "$DIALECT" "$1" > s.schema.json; }

# run <expected status> <expected text> <name> -- <command...>
run() {
  local status="$1" expected="$2" name="$3" out code=0
  shift 4
  cases=$((cases + 1))
  out="$("$@" 2>&1)" || code=$?
  if [ "$code" != "$status" ]; then
    fail "$name: exit $code, expected $status:"$'\n'"$out"
  elif [[ "$out" != *"$expected"* ]]; then
    fail "$name: output lacks \"$expected\":"$'\n'"$out"
  fi
}

# valid <name> <document>, invalid <name> <document> <pointer>: against s.schema.json.
valid() { printf '%s\n' "$2" > doc.json; run 0 "" "$1" -- "$CHECK" instance s.schema.json doc.json; }
invalid() { printf '%s\n' "$2" > doc.json; run 1 "doc.json#$3: " "$1" -- "$CHECK" instance s.schema.json doc.json; }

schema '"type": "integer"'
valid "integer" '3'
valid "integer written with a fraction of zero" '3.0'
invalid "fraction is not an integer" '3.5' ''
invalid "numeric string is not an integer" '"3"' ''
valid "integer too large for a native number" '123456789012345678901234567890'
schema '"type": "string"'
invalid "integer too large for a native number is not a string" '123456789012345678901234567890' ''
schema '"type": ["string", "null"]'
valid "one of two types" 'null'
invalid "neither type" 'true' ''
schema '"type": "number"'
valid "number" '2.5'
invalid "boolean is not a number" 'false' ''
schema '"type": "object", "properties": {"a": {"type": "array"}, "b": {"type": "boolean"}}'
valid "array and boolean" '{"a": [], "b": true}'
invalid "object is not an array" '{"a": {}}' '/a'
invalid "number is not a boolean" '{"b": 1}' '/b'

schema '"enum": ["a", 1, {"k": [true]}]'
valid "enum string" '"a"'
valid "enum number written another way" '1.0'
valid "enum object" '{"k": [true]}'
invalid "not in enum" '"b"' ''
invalid "string is not the number" '"1"' ''
schema '"const": {"x": 1, "y": [null]}'
valid "const object in another member order" '{"y": [null], "x": 1}'
invalid "const object with another value" '{"x": 1, "y": [false]}' ''

schema '"minimum": 1, "maximum": 3'
valid "within bounds" '3'
invalid "below the minimum" '0.5' ''
invalid "above the maximum" '4' ''
valid "bounds ignore strings" '"x"'
schema '"exclusiveMinimum": 1, "exclusiveMaximum": 3'
valid "within exclusive bounds" '2'
invalid "at the exclusive minimum" '1' ''
invalid "at the exclusive maximum" '3' ''

schema '"minLength": 2, "maxLength": 3'
valid "length in characters" '"ééé"'
invalid "too short" '"a"' ''
invalid "too long" '"abcd"' ''
schema '"pattern": "b+"'
valid "pattern matches anywhere" '"abbc"'
invalid "pattern does not match" '"ac"' ''
schema '"pattern": "^[a-z]+$"'
invalid "anchored pattern" '"ab1"' ''
invalid "an end anchor refuses a final newline, as in ECMA-262" '"ab\n"' ''
schema '"pattern": "^[$]a\\$$"'
valid "a dollar sign in a class or escaped is literal" '"$a$"'
invalid "a literal dollar sign is still required" '"$a"' ''

schema '"items": {"type": "integer"}, "minItems": 1, "maxItems": 3'
valid "items" '[1, 2]'
invalid "item of another type" '[1, "x"]' '/1'
invalid "too few items" '[]' ''
invalid "too many items" '[1, 2, 3, 4]' ''
schema '"uniqueItems": true'
valid "unique items" '[1, "1", {"a": 1}]'
invalid "repeated object in another member order" '[{"a": 1, "b": 2}, {"b": 2, "a": 1}]' '/1'
invalid "repeated number written another way" '[1, 1.0]' '/1'

schema '"type": "object", "required": ["a"], "properties": {"a": true}, "additionalProperties": false'
valid "required member" '{"a": 1}'
invalid "missing member reported at the object" '{}' ''
invalid "extra member reported at the member" '{"a": 1, "b": 2}' '/b'
schema '"properties": {"a/b": {"type": "string"}, "c~d": {"type": "string"}}'
invalid "pointer escapes a slash" '{"a/b": 1}' '/a~1b'
invalid "pointer escapes a tilde" '{"c~d": 1}' '/c~0d'
schema '"patternProperties": {"^x_": {"type": "integer"}}, "additionalProperties": {"type": "string"}'
valid "pattern and additional members" '{"x_a": 1, "other": "s"}'
invalid "pattern member" '{"x_a": "s"}' '/x_a'
invalid "additional member against its schema" '{"other": 1}' '/other'
schema '"propertyNames": {"pattern": "^[a-z]+$"}, "minProperties": 1, "maxProperties": 2'
valid "member names" '{"ab": 1}'
invalid "member name" '{"aB": 1}' '/aB'
invalid "too few members" '{}' ''
invalid "too many members" '{"a": 1, "b": 2, "c": 3}' ''
schema '"dependentRequired": {"b": ["a"]}'
valid "dependency met" '{"a": 1, "b": 2}'
invalid "dependency missing" '{"b": 2}' ''

schema '"allOf": [{"type": "integer"}, {"minimum": 2}]'
valid "all of" '2'
invalid "one of all fails" '1' ''
schema '"anyOf": [{"type": "string"}, {"type": "integer"}]'
valid "any of" '1'
invalid "none of any" 'true' ''
schema '"oneOf": [{"type": "integer"}, {"minimum": 2}]'
valid "exactly one" '1'
invalid "more than one" '3' ''
invalid "none of one" '1.5' ''
schema '"properties": {"a": {"oneOf": [{"type": "string"}, {"type": "object", "properties": {"b": {"type": "integer"}}}]}}'
invalid "a branch failure is reported at the union, not inside it" '{"a": {"b": "x"}}' '/a'
schema '"not": {"type": "string"}'
valid "not" '1'
invalid "matches what it must not" '"s"' ''
schema '"if": {"properties": {"k": {"const": "n"}}}, "then": {"properties": {"v": {"type": "integer"}}}, "else": {"properties": {"v": {"type": "string"}}}'
valid "then" '{"k": "n", "v": 1}'
valid "else" '{"k": "s", "v": "x"}'
invalid "then fails where its keyword applies" '{"k": "n", "v": "x"}' '/v'
invalid "else fails where its keyword applies" '{"k": "s", "v": 1}' '/v'

schema '"$defs": {"pos": {"type": "integer", "minimum": 1}}, "items": {"$ref": "#/$defs/pos"}'
valid "local reference" '[1, 2]'
invalid "local reference fails" '[1, 0]' '/1'
mkdir -p sub
printf '{%s, "$defs": {"name": {"type": "string", "minLength": 1}}}\n' "$DIALECT" > sub/other.schema.json
schema '"properties": {"n": {"$ref": "sub/other.schema.json#/$defs/name"}}'
valid "reference to another file" '{"n": "x"}'
invalid "reference to another file fails" '{"n": ""}' '/n'
printf '{%s, "$defs": {"a~b": {"const": 1}, "c/d": {"const": 2}}}\n' "$DIALECT" > sub/esc.schema.json
schema '"items": [true], "properties": {"x": {"$ref": "sub/esc.schema.json#/$defs/a~0b"}, "y": {"$ref": "sub/esc.schema.json#/$defs/c~1d"}}'
run 2 "items" "items takes one schema, never an array" -- "$CHECK" instance s.schema.json doc.json
schema '"properties": {"x": {"$ref": "sub/esc.schema.json#/$defs/a~0b"}, "y": {"$ref": "sub/esc.schema.json#/$defs/c~1d"}}'
valid "escaped reference fragments" '{"x": 1, "y": 2}'
invalid "escaped reference fragment fails" '{"y": 1}' '/y'
schema '"properties": {"t": true, "f": false}'
valid "true schema" '{"t": [1]}'
invalid "false schema" '{"f": 1}' '/f'
printf '"x"' > doc.json
run 0 "" "a fragment names the schema" -- "$CHECK" instance 'sub/other.schema.json#/$defs/name' doc.json
printf '{}' > doc.json
run 1 "doc.json#: is object" "a fragment schema refuses" -- "$CHECK" instance 'sub/other.schema.json#/$defs/name' doc.json

# Schemas the checker can't use stop it with status 2 before any document is judged.
printf '1\n' > doc.json
schema '"format": "email"'
run 2 'the keyword "format" is not one' "a keyword it doesn't implement" -- "$CHECK" instance s.schema.json doc.json
schema '"$defs": {"unused": {"minContains": 1}}'
run 2 'the keyword "minContains"' "an unknown keyword in an unused definition" -- "$CHECK" instance s.schema.json doc.json
printf '{"type": "integer"}\n' > s.schema.json
run 2 'declare "$schema"' "no dialect" -- "$CHECK" instance s.schema.json doc.json
printf '{"$schema": "http://json-schema.org/draft-07/schema#", "type": "integer"}\n' > s.schema.json
run 2 'declare "$schema"' "another dialect" -- "$CHECK" instance s.schema.json doc.json
schema '"$ref": "https://example.com/s.json"'
run 2 "names a URI" "a remote reference" -- "$CHECK" instance s.schema.json doc.json
schema '"$defs": {"a": {"$ref": "#/$defs/missing"}}'
run 2 "names nothing" "a reference to nothing, even unused" -- "$CHECK" instance s.schema.json doc.json
schema '"$ref": "gone.schema.json"'
run 2 "gone.schema.json: cannot be read" "a reference to a missing file" -- "$CHECK" instance s.schema.json doc.json
schema '"$ref": "#defs"'
run 2 "write the fragment as a JSON pointer" "a fragment that is not a pointer" -- "$CHECK" instance s.schema.json doc.json
schema '"pattern": "(unclosed"'
run 2 "does not compile" "a pattern that does not compile" -- "$CHECK" instance s.schema.json doc.json
schema '"type": "integr"'
run 2 '"type" names JSON types' "an unknown type" -- "$CHECK" instance s.schema.json doc.json
schema '"minLength": -1'
run 2 '"minLength" is an integer' "a negative length" -- "$CHECK" instance s.schema.json doc.json
schema '"required": "a"'
run 2 '"required" is an array' "required as a string" -- "$CHECK" instance s.schema.json doc.json
schema '"anyOf": []'
run 2 "non-empty array of schemas" "an empty anyOf" -- "$CHECK" instance s.schema.json doc.json
schema '"$ref": "#"'
run 2 "deeper than" "a schema that refers only to itself" -- "$CHECK" instance s.schema.json doc.json
printf '{"$schema": ' > s.schema.json
run 2 "not valid JSON" "a schema that is not JSON" -- "$CHECK" instance s.schema.json doc.json
schema '"type": "integer"'
printf '[1,' > doc.json
run 1 "doc.json: not valid JSON" "a document that is not JSON" -- "$CHECK" instance s.schema.json doc.json
run 2 "usage:" "no arguments" -- "$CHECK"
run 2 "usage:" "samples without the manifest schema" -- "$CHECK" samples m.json

# The samples mode, with the repository's own manifest schema.
MS="$ROOT/spec/conventions/fixtures.schema.json"
mkdir -p area/fixtures
printf '{%s, "type": "object", "required": ["n"], "properties": {"n": {"type": "integer"}}, "$defs": {"s": {"type": "string"}}}\n' \
  "$DIALECT" > area/thing.schema.json
# manifest <file> <schema> <cases>: writes a schema-sample manifest.
manifest() {
  printf '{"formatVersion": 1, "description": "Samples.", "schema": "%s", "cases": [%s]}\n' "$2" "$3" > "$1"
}
GOOD='{"name": "good", "covers": "a", "input": {"json": {"n": 1}}, "expected": {"valid": true}}'
BAD='{"name": "bad", "covers": "a", "input": {"json": {"n": "x"}}, "expected": {"valid": false, "pointer": "/n"}}'
manifest area/fixtures/thing.json ../thing.schema.json "$GOOD, $BAD"
run 0 "" "samples that hold" -- "$CHECK" samples --manifest-schema "$MS" --cover area area/fixtures/thing.json
printf '{"cases": "not a manifest"}\n' > area/fixtures/other.json
run 0 "" "a manifest that names no schema is skipped" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json area/fixtures/other.json
manifest area/fixtures/thing.json ../thing.schema.json "$GOOD, $BAD, $GOOD"
run 1 'two cases are named "good"' "a repeated case name" -- "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../thing.schema.json \
  '{"name": "good", "covers": "a", "input": {"json": {}}, "expected": {"valid": true}}, '"$BAD"
run 1 'case "good" should be valid, but fails at ""' "a valid sample that fails" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../thing.schema.json \
  "$GOOD"', {"name": "bad", "covers": "a", "input": {"json": {"n": 2}}, "expected": {"valid": false, "pointer": "/n"}}'
run 1 'case "bad" should fail at "/n", but the sample is valid' "an invalid sample that holds" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../thing.schema.json \
  "$GOOD"', {"name": "bad", "covers": "a", "input": {"json": {"n": "x"}}, "expected": {"valid": false, "pointer": ""}}'
run 1 'case "bad" should fail at "", but fails at "/n"' "an invalid sample that fails elsewhere" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../thing.schema.json "$GOOD"
run 1 "area/thing.schema.json: has no invalid sample" "no invalid sample" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../thing.schema.json "$BAD"
run 1 "area/thing.schema.json: has no valid sample" "no valid sample" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json '../thing.schema.json#/$defs/s' \
  '{"name": "good", "covers": "a", "input": {"json": "s"}, "expected": {"valid": true}}'
run 1 'area/thing.schema.json#/$defs/s: has no invalid sample' "outcomes count per fragment" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
run 1 "area/thing.schema.json: has no schema samples" "a covered schema without samples" -- \
  "$CHECK" samples --manifest-schema "$MS" --cover area area/fixtures/other.json
manifest area/fixtures/thing.json ../thing.schema.json "$GOOD"', {"name": "bad", "covers": "a", "input": {"json": 1}, "expected": {"valid": false}}'
run 1 "area/fixtures/thing.json#/cases/1/expected: lacks the required member \"pointer\"" "a manifest the manifest schema refuses" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json ../gone.schema.json "$GOOD, $BAD"
run 1 "area/fixtures/thing.json: the schema it names can't be used: area/gone.schema.json: cannot be read" \
  "a manifest naming a missing schema" -- "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
manifest area/fixtures/thing.json '../thing.schema.json#/$defs/none' "$GOOD, $BAD"
run 1 "the schema it names can't be used" "a fragment that names nothing" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/thing.json
printf '{' > area/fixtures/broken.json
run 1 "area/fixtures/broken.json: not valid JSON" "a manifest that is not JSON" -- \
  "$CHECK" samples --manifest-schema "$MS" area/fixtures/broken.json
run 1 "missing: cannot be read" "a cover folder that is missing" -- \
  "$CHECK" samples --manifest-schema "$MS" --cover missing

if [ "$failures" -gt 0 ]; then
  echo "schema-check-test: $failures of $cases cases failed" >&2
  exit 1
fi
echo "schema-check-test: $cases cases passed"
