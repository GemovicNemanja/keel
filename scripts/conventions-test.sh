#!/usr/bin/env bash
# Tests scripts/conventions.sh against a throwaway git repository (`make test-scripts`, part of
# `make test`). It copies this repository's tree, checks that the copy passes, then plants one
# violation at a time and expects the refusal that names it, so a check taken out of the script
# fails here. Text the checks refuse is put together at run time, because this file is checked by
# the same script.
set -euo pipefail
export LC_ALL=C

SRC="$(git rev-parse --show-toplevel)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/keel-conventions-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
REPO="$WORK/repo"
mkdir -p "$REPO"

# The tree as git would track it.
(cd "$SRC" && git ls-files -z --cached --others --exclude-standard) \
  | (cd "$SRC" && perl -0ne 'chomp; print "$_\0" if -e || -l') \
  | (cd "$SRC" && tar -cf - --null -T -) | (cd "$REPO" && tar -xf -)
cd "$REPO"
# A git hook that keeps GIT_DIR, GIT_INDEX_FILE and the like could run this test with them pointing
# at the repository being committed (the pre-commit hooks drop them), where `git init` and
# `git config` below would rewrite its configuration and index. Every git command here acts on the
# copy only: those variables go, and the test stops before writing anything while git still sees a
# repository around the copy.
unset $(git rev-parse --local-env-vars)
if git rev-parse --git-dir >/dev/null 2>&1; then
  echo "conventions-test: FAIL git sees a repository around the throwaway copy; refusing to write to it" >&2
  exit 1
fi
git init --quiet -b main
git config user.name "Conventions Test"
git config user.email "test@example.invalid"

# The private product-name list lives outside the repository, and the repository holds none.
if (cd "$SRC" && git ls-files --cached --others --exclude-standard) | grep -Eq '(^|/)product-names(\.[^/]*)?$'; then
  echo "conventions-test: FAIL the repository holds a product-name list; it lives outside the repository" >&2
  exit 1
fi

# The test's own list, in the temporary folder, holds invented names, never a real one: a name with a
# comment line above it, a second name indented with a trailing comment, and a third named only in a
# comment, which must not count. The names are put together at run time, because this file is checked
# by the same script. CI is unset so a missing list behaves as on a Mac unless a case sets it.
PRODUCT="zor""blat"
SECOND="quil""moth"
COMMENTED="frab""nitz"
MASK='***'
LIST="$WORK/product-names"
printf '# Invented names for the convention test; %s is only a comment.\n%s\n\n   %s   # a trailing comment\n' \
  "$COMMENTED" "$PRODUCT" "$SECOND" > "$LIST"
export KEEL_PRODUCT_NAMES_FILE="$LIST"
unset CI

# A well-formed package, so the baseline holds Swift for the code checks to read. It takes the name
# of the first product the plan lists that has no package yet, so it has a row in
# scripts/budgets.tsv and never lands on a real package.
PKG=""
while IFS=$'\t' read -r product budget; do
  case "$product" in '#'* | '') continue ;; esac
  [ -e "Sources/$product" ] || { PKG="$product" BUDGET="$budget"; break; }
done < scripts/budgets.tsv
if [ -z "$PKG" ]; then
  echo "conventions-test: FAIL every product of scripts/budgets.tsv has a package; plant another name" >&2
  exit 1
fi
mkdir -p "Sources/$PKG" "Tests/${PKG}Tests"
printf '# Agent rules — %s\n\nA package the convention test plants.\n' "$PKG" > "Sources/$PKG/AGENTS.md"
ln -s AGENTS.md "Sources/$PKG/CLAUDE.md"
printf '/// Returns one.\npublic func one() -> Int { 1 }\n' > "Sources/$PKG/One.swift"
printf 'import Testing\n\n@Test func one() {}\n' > "Tests/${PKG}Tests/OneTests.swift"
git add --all
git commit --quiet --no-gpg-sign -m "chore: baseline"

failures=0
cases=0
fail() { echo "conventions-test: FAIL $*" >&2; failures=$((failures + 1)); }
reset_tree() { git reset --quiet --hard; git clean --quiet -fdx; }

# Whatever a check prints, it never prints a listed name, in any case: refusals give a position.
leaks_name() {
  printf '%s' "$1" | grep -qiE "$PRODUCT|$SECOND"
}

# expect_refusal <name> <expected text> -- <command...>
expect_refusal() {
  local name="$1" expected="$2" out
  shift 3
  cases=$((cases + 1))
  if out="$("$@" 2>&1)"; then
    fail "$name: passed, expected a refusal naming \"$expected\""
  elif [[ "$out" != *"$expected"* ]]; then
    fail "$name: refused without \"$expected\":"$'\n'"$out"
  elif leaks_name "$out"; then
    fail "$name: the refusal prints a product name:"$'\n'"$out"
  fi
}

# expect_pass <name> [<expected text>] -- <command...>
expect_pass() {
  local name="$1" expected="" out
  shift
  if [ "$1" != -- ]; then expected="$1"; shift; fi
  shift
  cases=$((cases + 1))
  if ! out="$("$@" 2>&1)"; then
    fail "$name: refused:"$'\n'"$out"
  elif [[ "$out" != *"$expected"* ]]; then
    fail "$name: passed without \"$expected\":"$'\n'"$out"
  fi
}

conventions() { scripts/conventions.sh "$@"; }

expect_pass "the baseline passes" -- conventions

# Each case plants one violation, runs the check, and resets the tree.
plant() {
  local name="$1" expected="$2"
  shift 2
  "$@"
  expect_refusal "$name" "$expected" -- conventions
  reset_tree
}

EMOJI_TEXT="$(printf '\xf0\x9f\x98\x80')"
TICKET="K""14"
CONSUMER_TICKET="M""1.4"
CONSUMER_SPIKE="S""-3"
CONSUMER_DECISION="OD""-12"
CONSUMER_OLD_DECISION="UOD""-60"
HOME_PATH="/Us""ers/someone"
# The invented product name, spelled into an identifier.
PRODUCT_IDENT="$(printf '%s' "${PRODUCT:0:1}" | tr '[:lower:]' '[:upper:]')${PRODUCT:1}Paths"
MANIFEST_HEAD='// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Keel",'

plant "root CLAUDE.md is a file" "CLAUDE.md must be a symlink to AGENTS.md" \
  sh -c 'rm CLAUDE.md && echo rules > CLAUDE.md'
plant "package CLAUDE.md missing" "Sources/$PKG/CLAUDE.md: must be a symlink" \
  rm "Sources/$PKG/CLAUDE.md"
plant "package without rules" "missing Sources/KeelExtra/AGENTS.md" \
  sh -c 'mkdir -p Sources/KeelExtra Tests/KeelExtraTests && echo "let x = 1" > Sources/KeelExtra/X.swift'
plant "package without tests" "missing Tests/${PKG}Tests" \
  rm -r "Tests/${PKG}Tests"
plant "missing NOTICE" "missing NOTICE" \
  rm NOTICE
plant "spec area without README" "missing spec/sample/README.md" \
  sh -c 'mkdir -p spec/sample && echo "{}" > spec/sample/cases.json'
plant "emoji" "remove the emoji" \
  sh -c "echo 'A line $EMOJI_TEXT here' >> README.md"
plant "plan identifier" "remove the plan identifier" \
  sh -c "echo 'Done in $TICKET.' >> docs/agent-guide.md"
plant "Keel ticket in a fixture" "remove the plan identifier" \
  sh -c "mkdir -p spec/sample/fixtures && printf '# Sample\n\ncases.json\n' > spec/sample/README.md && printf '{\"note\": \"$TICKET\"}\n' > spec/sample/fixtures/cases.json"
plant "consumer ticket in the README" "the consumer identifier" \
  sh -c "echo 'Needed by $CONSUMER_TICKET.' >> README.md"
plant "consumer ticket in the plan" "the consumer identifier" \
  sh -c "echo 'Needed by $CONSUMER_TICKET.' >> PLAN.md"
plant "consumer spike in a fixture" "the consumer identifier" \
  sh -c "mkdir -p spec/sample/fixtures && printf '# Sample\n\ncases.json\n' > spec/sample/README.md && printf '{\"note\": \"$CONSUMER_SPIKE\"}\n' > spec/sample/fixtures/cases.json"
plant "consumer decision in a decision record" "the consumer identifier" \
  sh -c "echo 'As $CONSUMER_DECISION decided.' >> spec/decisions/0001-founding.md"
plant "older consumer decision form in the template" "the consumer identifier" \
  sh -c "echo 'See $CONSUMER_OLD_DECISION.' >> .github/pull_request_template.md"
plant "absolute home path" "an absolute home path" \
  sh -c "echo 'See $HOME_PATH/notes.' >> README.md"
plant "agent guide over its cap" "over its cap of" \
  sh -c 'for i in $(seq 1 160); do echo "line $i" >> docs/agent-guide.md; done'
plant "long line in the rules" "over the line cap" \
  sh -c 'printf -- "- %0450d\n" 0 >> AGENTS.md'
plant "broken link" "links to missing.md, which does not exist" \
  sh -c 'echo "[gone](missing.md)" >> README.md'
# A Mac's file system can't hold two names that differ only in case, so the second goes in the index.
plant "case conflict" "differs only in case" \
  sh -c 'git update-index --add --cacheinfo "100644,$(git hash-object -w README.md),readme.md"'
plant "trailing whitespace" "trailing whitespace" \
  sh -c 'printf "text   \n" >> README.md'
plant "carriage return" "a carriage return" \
  sh -c 'printf "text\r\n" >> README.md'
plant "invalid JSON" "not valid JSON" \
  sh -c 'echo "{" > .claude/settings.json'
plant "conflict marker" "a merge conflict marker" \
  sh -c 'printf "<<<<<<< HEAD\n" >> README.md'
plant "large file" "larger than 512 KB" \
  sh -c 'head -c 600000 /dev/zero | tr "\0" "a" > docs/big.txt'
plant "decision without index row" "has no row in the spec/decisions/README.md index" \
  sh -c 'mkdir -p spec/decisions && printf "# Decisions\n" > spec/decisions/README.md && printf "# 0001 A title\n" > spec/decisions/0001-a-title.md'
# The index check matches rows to records by number, so the planted row names a number no record
# in the copied tree takes.
plant "index row without decision" "which has no file" \
  sh -c 'mkdir -p spec/decisions && printf "# Decisions\n\n| [9999](9999-gone.md) | Gone |\n" > spec/decisions/README.md'
plant "fixture manifest not listed" "is not listed in spec/sample/README.md" \
  sh -c 'mkdir -p spec/sample/fixtures && echo "# Sample" > spec/sample/README.md && echo "{}" > spec/sample/fixtures/cases.json'
# plant_sample <cases>: an area with an integer schema and a schema-sample manifest holding <cases>.
plant_sample() {
  mkdir -p spec/sample/fixtures
  printf '# Sample\n\ncases.json\n' > spec/sample/README.md
  printf '{"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "integer"}\n' > spec/sample/thing.schema.json
  printf '{"formatVersion": 1, "description": "Samples.", "schema": "../thing.schema.json", "cases": [%s]}\n' "$1" \
    > spec/sample/fixtures/cases.json
}
SAMPLE_VALID='{"name": "one", "covers": "a", "input": {"json": 1}, "expected": {"valid": true}}'
SAMPLE_INVALID='{"name": "two", "covers": "a", "input": {"json": "x"}, "expected": {"valid": false, "pointer": ""}}'
plant "schema sample with the wrong outcome" 'case "one" should be valid' \
  plant_sample '{"name": "one", "covers": "a", "input": {"json": "x"}, "expected": {"valid": true}}, '"$SAMPLE_INVALID"
plant "schema without an invalid sample" "spec/sample/thing.schema.json: has no invalid sample" \
  plant_sample "$SAMPLE_VALID"
plant "schema-sample manifest the manifest schema refuses" "lacks the required member" \
  plant_sample '{"name": "one", "covers": "a", "input": {"json": 1}}, '"$SAMPLE_INVALID"
plant "conventions schema without samples" "spec/conventions/extra.schema.json: has no schema samples" \
  sh -c 'printf "{\"\$schema\": \"https://json-schema.org/draft/2020-12/schema\"}\n" > spec/conventions/extra.schema.json'
plant_sample "$SAMPLE_VALID, $SAMPLE_INVALID"
expect_pass "a schema-sample manifest with both outcomes" -- conventions
reset_tree
# plant_data <json>: an area with an object schema and a data file holding <json>.
plant_data() {
  mkdir -p spec/sample
  printf '# Sample\n' > spec/sample/README.md
  printf '{"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object", "required": ["n"]}\n' \
    > spec/sample/thing.schema.json
  printf '%s\n' "$1" > spec/sample/data.json
}
plant "data file its schema refuses" "spec/sample/data.json#" \
  plant_data '{"$schema": "./thing.schema.json"}'
plant_data '{"$schema": "./thing.schema.json", "n": 1}'
expect_pass "a data file its schema accepts" -- conventions
reset_tree
plant "design default its schema refuses" "spec/design/default.json#/radius/md" \
  perl -0pi -e 's/"md": 6/"md": -6/' spec/design/default.json
plant "product name in Swift" "a product name" \
  sh -c "printf 'let ${PRODUCT_IDENT} = 1\n' > Sources/$PKG/Paths.swift"
plant "product name in a test" "a product name" \
  sh -c "printf 'let name = \"${PRODUCT}\"\n' > Tests/${PKG}Tests/Name.swift"
plant "product name in a spec fixture" "a product name" \
  sh -c "mkdir -p spec/sample/fixtures && printf '# Sample\n\ncases.json\n' > spec/sample/README.md && printf '{\"server\": \"${PRODUCT}\"}\n' > spec/sample/fixtures/cases.json"
plant "product name in vendored tooling" "a product name" \
  sh -c "mkdir -p tooling && printf 'app=${PRODUCT}\\n' > tooling/product.txt"
plant "product name in the plan's prose" "a product name" \
  sh -c "echo 'The first consumer is ${PRODUCT_IDENT}.' >> PLAN.md"
plant "product name in spec prose" "a product name" \
  sh -c "mkdir -p spec/sample && printf '# Sample\n\nProse may not name %s.\n' '${PRODUCT}' > spec/sample/README.md"
plant "product name in a workflow" "a product name" \
  sh -c "echo '# for ${PRODUCT}' >> .github/workflows/ci.yml"
plant "product name in a path" "docs/${MASK}-notes.md: a product name" \
  sh -c "echo notes > docs/${PRODUCT}-notes.md"
plant "the second, indented name" "a product name" \
  sh -c "echo 'Built for ${SECOND}.' | tr '[:lower:]' '[:upper:]' >> README.md"
plant "product name in a binary file" "a product name in a binary or non-UTF-8 file" \
  sh -c "printf 'x\\000for ${PRODUCT}\\n' > docs/blob.bin"
plant "product name in a non-UTF-8 file" "a product name in a binary or non-UTF-8 file" \
  sh -c "printf 'caf\\351 ${PRODUCT}\\n' > docs/latin.txt"
plant "product name in UTF-16 text" "a product name in a binary or non-UTF-8 file" \
  sh -c "printf '%s' '${PRODUCT}' | perl -pe 's/(.)/\$1\\x00/g' > docs/wide.txt"
plant "product name in a symlink target" "docs/link (its link target): a product name" \
  ln -s "../${PRODUCT}/notes.md" docs/link
plant "a product-name list in the repository" "the list lives outside the repository" \
  sh -c "printf '# names\n' > scripts/product-names.txt"
plant "a product-name list under another folder" "the list lives outside the repository" \
  sh -c "mkdir -p docs/private && printf '# names\n' > docs/private/product-names"
plant "domain word in Swift" "the domain word \"meals\"" \
  sh -c "printf 'let mealsPerDay = 3\n' > Sources/$PKG/Count.swift"
plant "domain word in a spec table" "the domain word \"workout\"" \
  sh -c 'mkdir -p spec/sample && printf "# Sample\n\n| Key | Use |\n|---|---|\n| name | a workout |\n" > spec/sample/README.md'
plant "stale allowlist entry" "does not exist; remove the line" \
  sh -c 'echo "kcal spec/gone.json the registry names the symbol" >> scripts/domain-words-allow.txt'
plant "allowlist word not denied" "is in no list under scripts/domain-words/" \
  sh -c 'echo "banana README.md not a domain word here" >> scripts/domain-words-allow.txt'
LIMIT_TEXT="At most ""three agents work here."
plant "single-home fact" "states a fact whose one home is AGENTS.md" \
  sh -c "echo '$LIMIT_TEXT' >> README.md"
plant "manifest without the macOS floor" "declare the macOS floor" \
  sh -c "printf '%s\n  platforms: [.iOS(.v18)]\n)\n' '$MANIFEST_HEAD' > Package.swift"
plant "manifest with another macOS floor" "is not the macOS floor" \
  sh -c "printf '%s\n  platforms: [.macOS(.v26)]\n)\n' '$MANIFEST_HEAD' > Package.swift"
plant "fatalError outside tests" "outside tests; return a typed error" \
  sh -c "printf 'func f() { fatalError(\"x\") }\n' > Sources/$PKG/F.swift"
plant "unsafe code without SAFETY" "needs a // SAFETY: comment" \
  sh -c "printf 'final class A: @unchecked Sendable {}\n' > Sources/$PKG/A.swift"
plant "home folder in a test" "a home folder in a test" \
  sh -c "printf 'let p = \"~/x\"\n' > Tests/${PKG}Tests/P.swift"
# A quarantined app bundle in a test makes macOS show its "is damaged" dialog: the attribute and an
# app bundle in one file under Tests/ are refused, in any file type and however the name is built.
plant "quarantined app bundle in a test" "com.apple.quarantine with an app bundle at line 1" \
  sh -c "printf 'let a = \"A.app\"\nlet q = \"com.apple.quarantine\"\n' > Tests/${PKG}Tests/Q.swift"
plant "quarantined app bundle in a test script" "Tests/${PKG}Tests/q.sh:2: com.apple.quarantine" \
  sh -c "printf 'mkdir A.app\nxattr -w com.apple.quarantine x A.app\n' > Tests/${PKG}Tests/q.sh"
plant "quarantined app bundle named by extension" "com.apple.quarantine with an app bundle" \
  sh -c "printf 'let q = \"com.apple.quarantine\"\nlet u = base.appendingPathExtension(\"app\")\n' > Tests/${PKG}Tests/Q.swift"

# Domain words: every vendored list counts, and the scope is code and contracts in Sources/, Tests/,
# tooling/ and spec/, with Markdown checked only in its table rows.
plant "domain word in vendored tooling" "tooling/repo/hook.sh:2: the domain word \"recipes\"" \
  sh -c 'mkdir -p tooling/repo && printf "#!/bin/sh\n# lists recipes\n" > tooling/repo/hook.sh'
plant "domain word in a tooling table" "the domain word \"moods\"" \
  sh -c 'mkdir -p tooling/repo && printf "# Tooling\n\n| Key | Use |\n|---|---|\n| a | moods |\n" > tooling/repo/README.md'
plant "domain word in a spec corpus file" "spec/sample/cases.yaml:1: the domain word \"insulin\"" \
  sh -c 'mkdir -p spec/sample && echo "# Sample" > spec/sample/README.md && echo "dose: insulin" > spec/sample/cases.yaml'
plant "domain word in a package resource" "the domain word \"vehicles\"" \
  sh -c "printf '{\"vehicles\": 1}\n' > Sources/$PKG/data.json"
plant "domain word in a test" "the domain word \"glucose\"" \
  sh -c "printf 'let glucoseLevel = 1\n' > Tests/${PKG}Tests/Level.swift"
plant "domain word from a second vendored list" "the domain word \"widgetry\"" \
  sh -c "printf '# A second list.\nwidgetry\n' > scripts/domain-words/second-consumer.txt && printf 'let widgetry = 1\n' > Sources/$PKG/W.swift"
plant "a malformed word list line" "scripts/domain-words/first-consumer.txt:" \
  sh -c 'echo "Two Words" >> scripts/domain-words/first-consumer.txt'
plant "a word list without words" "scripts/domain-words/empty.txt: holds no words" \
  sh -c 'echo "# nothing yet" > scripts/domain-words/empty.txt'
plant "no word list at all" "scripts/domain-words/: holds no word list" \
  sh -c 'rm -r scripts/domain-words'

# Emoji in more places than the line check above: a symbol and a flag.
plant "emoji symbol in Swift" "remove the emoji" \
  sh -c "printf 'let s = \"%s\"\n' '$(printf '\xe2\x9c\x85')' > Sources/$PKG/S.swift"
plant "emoji flag in a spec fixture" "remove the emoji" \
  sh -c "mkdir -p spec/sample/fixtures && printf '# Sample\n\ncases.json\n' > spec/sample/README.md && printf '{\"f\": \"%s\"}\n' '$(printf '\xf0\x9f\x87\xa9\xf0\x9f\x87\xaa')' > spec/sample/fixtures/cases.json"

# SAFETY: comments state an invariant, sit directly above the unsafe code, and are needed in tests too.
plant "empty SAFETY comment" "needs a // SAFETY: comment on the line above stating the invariant" \
  sh -c "printf '// SAFETY:\nfinal class A: @unchecked Sendable {}\n' > Sources/$PKG/A.swift"
plant "SAFETY comment apart from its code" "needs a // SAFETY: comment" \
  sh -c "printf '// SAFETY: never mutated.\n\nnonisolated(unsafe) var a = 1\n' > Sources/$PKG/A.swift"
plant "SAFETY comment above other code" "needs a // SAFETY: comment" \
  sh -c "printf '// SAFETY: never mutated.\nlet b = 2\nnonisolated(unsafe) var a = 1\n' > Sources/$PKG/A.swift"
plant "unsafe code in a test without SAFETY" "\"unowned(unsafe)\" needs a // SAFETY: comment" \
  sh -c "printf 'final class T { unowned(unsafe) let o: AnyObject; init(o: AnyObject) { self.o = o } }\n' > Tests/${PKG}Tests/T.swift"
plant "unsafe pointer without SAFETY" "\"UnsafeMutableRawBufferPointer\" needs a // SAFETY: comment" \
  sh -c "printf 'func f(_ p: UnsafeMutableRawBufferPointer) {}\n' > Sources/$PKG/P.swift"
plant "opaque pointer without SAFETY" "\"OpaquePointer\" needs a // SAFETY: comment" \
  sh -c "printf 'func f(_ p: OpaquePointer) {}\n' > Sources/$PKG/P.swift"
plant "autoreleasing pointer without SAFETY" "\"AutoreleasingUnsafeMutablePointer\" needs a // SAFETY: comment" \
  sh -c "printf 'func f(_ p: AutoreleasingUnsafeMutablePointer<AnyObject?>) {}\n' > Sources/$PKG/P.swift"
plant "unsafeBitCast without SAFETY" "\"unsafeBitCast\" needs a // SAFETY: comment" \
  sh -c "printf 'let x = unsafeBitCast(1, to: UInt.self)\n' > Sources/$PKG/P.swift"

# Size budgets: one row per product of PLAN.md §2.1, and one for every package.
plant "package without a budget row" "Sources/KeelExtra: has no row in scripts/budgets.tsv" \
  sh -c 'mkdir -p Sources/KeelExtra Tests/KeelExtraTests && printf "# Agent rules\n" > Sources/KeelExtra/AGENTS.md && ln -s AGENTS.md Sources/KeelExtra/CLAUDE.md && echo "let x = 1" > Sources/KeelExtra/X.swift'
plant "budget row for an unplanned product" "KeelExtra is not a product of PLAN.md §2.1" \
  sh -c 'printf "KeelExtra\t100\n" >> scripts/budgets.tsv'
plant "planned product without a budget row" "no row for $PKG, a product of PLAN.md §2.1" \
  sh -c "grep -v '^$PKG	' scripts/budgets.tsv > b.tmp && mv b.tmp scripts/budgets.tsv"
plant "a second budget row" "KeelYAML has a second row" \
  sh -c 'printf "KeelYAML\t900\n" >> scripts/budgets.tsv'
plant "a malformed budget row" "write <product><tab><source lines>" \
  sh -c 'echo "KeelYAML about 800" >> scripts/budgets.tsv'
plant "a plan without products" "§2.1 lists no product" \
  sh -c 'perl -i -ne "print unless /^\| \x60Keel/" PLAN.md'

# What passes: the floor alone, an allowlisted word in its file, unsafe code with its SAFETY
# comment, a domain word in spec prose, a Keel ticket ID in the plan, and the quarantine attribute on
# a test's plain bundle, an app path in a test without it, and both together outside Tests/.
printf '%s\n  platforms: [.macOS(.v15)]\n)\n' "$MANIFEST_HEAD" > Package.swift
printf 'let protein = 1\n' > "Sources/$PKG/Allowed.swift"
echo "protein Sources/$PKG/Allowed.swift a reviewed exception for this test" >> scripts/domain-words-allow.txt
printf '// SAFETY: the value is never mutated after init.\nfinal class B: @unchecked Sendable {}\n' > "Sources/$PKG/B.swift"
mkdir -p spec/sample && printf '# Sample\n\nProse may name a workout as an example.\n' > spec/sample/README.md
echo "Keel's own $TICKET is planned here." >> PLAN.md
printf '// SAFETY: the pointer is valid for the call,\n// as the caller guarantees.\nfunc f(_ p: OpaquePointer) {}\n' > "Sources/$PKG/C.swift"
printf '// SAFETY: written once before any test reads it.\nnonisolated(unsafe) var shared = 1\n' > "Tests/${PKG}Tests/Shared.swift"
mkdir -p tooling/repo && printf '# Tooling\n\nProse may name a recipe as an example.\n' > tooling/repo/README.md
printf 'let a = \"A\"\nlet q = \"com.apple.quarantine\"\n' > "Tests/${PKG}Tests/Plain.swift"
printf 'let p = \"/Applications/Example.app\"\n' > "Tests/${PKG}Tests/Path.swift"
printf 'let q = \"com.apple.quarantine\"\nlet p = \"/Applications/Example.app\"\n' > "Sources/$PKG/Q.swift"
expect_pass "the floor, an allowlisted word, documented unsafe code, prose, a Keel ticket and quarantine apart from an app bundle pass" -- conventions
reset_tree

# A name the list holds only in a comment is not refused.
echo "A note on ${COMMENTED}." >> README.md
expect_pass "a name in a comment of the list" -- conventions
reset_tree

# The list itself: where it is looked for, and what happens without it.
MISSING="$WORK/no-such-list"
expect_refusal "a missing list on a Mac fails" "the private product-name list is missing" -- \
  env KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh
expect_refusal "a missing list on a Mac says how to create it" "chmod 600" -- \
  env KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh
expect_refusal "a missing list on a Mac fails a subject check" "the private product-name list is missing" -- \
  env KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh subject "feat(yaml): report the byte span of each scalar"
expect_pass "a missing list in CI skips and says so" "the product-name check was skipped" -- \
  env CI=true KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh
expect_pass "a missing list in CI skips for a subject" "the product-name check was skipped" -- \
  env CI=true KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh subject "feat(yaml): report the byte span of each scalar"
echo "For ${PRODUCT}." >> README.md
expect_pass "a skipped check refuses no name" "the product-name check was skipped" -- \
  env CI=true KEEL_PRODUCT_NAMES_FILE="$MISSING" scripts/conventions.sh
expect_refusal "a list that is present is read in CI" "a product name" -- env CI=true scripts/conventions.sh
reset_tree
mkdir -p "$WORK/home/.config/keel"
expect_refusal "the default list is missing" "the private product-name list is missing" -- \
  env -u KEEL_PRODUCT_NAMES_FILE HOME="$WORK/home" scripts/conventions.sh
cp "$LIST" "$WORK/home/.config/keel/product-names"
echo "For ${PRODUCT}." >> README.md
expect_refusal "the default list is read" "a product name" -- \
  env -u KEEL_PRODUCT_NAMES_FILE HOME="$WORK/home" scripts/conventions.sh
reset_tree
printf '# comments only\n\n' > "$WORK/empty-list"
expect_refusal "a list with no names" "holds no names" -- env KEEL_PRODUCT_NAMES_FILE="$WORK/empty-list" scripts/conventions.sh
printf '%s\n%s Two\n' "$SECOND" "$PRODUCT" > "$WORK/bad-list"
expect_refusal "a malformed list line" "line 2: write one lowercase name" -- \
  env KEEL_PRODUCT_NAMES_FILE="$WORK/bad-list" scripts/conventions.sh

# Subjects and branch names.
expect_pass "a good subject" -- conventions subject "feat(yaml): report the byte span of each scalar"
expect_refusal "unknown type" "with a type from" -- conventions subject "feature: add a thing"
expect_refusal "capital summary" "start the summary with a lowercase letter" -- conventions subject "fix: Add a thing"
expect_refusal "trailing period" "drop the trailing period" -- conventions subject "fix: add a thing."
expect_refusal "long subject" "keep it under 70 characters" -- conventions subject "fix: $(printf 'a%.0s' $(seq 1 70))"
expect_refusal "emoji subject" "remove the emoji" -- conventions subject "fix: add a thing $EMOJI_TEXT"
expect_refusal "plan identifier subject" "remove plan identifiers" -- conventions subject "fix: finish $TICKET"
expect_refusal "consumer identifier subject" "remove plan identifiers" -- conventions subject "fix: unblock $CONSUMER_TICKET"
expect_refusal "product name subject" "a product name" -- conventions subject "fix: serve ${PRODUCT_IDENT}"
expect_pass "a good branch" -- conventions branch "feat/byte-spans"
expect_refusal "bad branch" "name topic branches" -- conventions branch "Feature/Byte_Spans"
expect_refusal "product name branch" "a product name" -- conventions branch "feat/${PRODUCT}-paths"
expect_refusal "a refused subject masks the name" "fix: serve ${MASK}Paths" -- conventions subject "fix: serve ${PRODUCT_IDENT}"
# A refusal for another reason that quotes the text masks the name too.
expect_refusal "a malformed subject masks the name" "'Feature: serve ${MASK}Paths': write" -- \
  conventions subject "Feature: serve ${PRODUCT_IDENT}"
expect_refusal "a malformed branch masks the name" "'Feat/${MASK}_Paths': name topic branches" -- \
  conventions branch "Feat/${PRODUCT}_Paths"

# Commit messages, as the commit-msg hook passes them.
printf 'feat(yaml): report the byte span of each scalar\n\nSpans let a consumer point at the bytes.\n# a comment\n' > "$WORK/msg-good"
printf 'feat(yaml): report the byte span of each scalar\n\nThe first consumer, %s, needs it.\n' "$PRODUCT" > "$WORK/msg-product"
printf 'feat(yaml): report the byte span of each scalar\n\nNeeded by %s.\n' "$CONSUMER_TICKET" > "$WORK/msg-ticket"
printf 'Merge branch main into feat/byte-spans\n' > "$WORK/msg-merge"
printf 'Merge branch main into feat/byte-spans\n\nFor %s.\n' "$PRODUCT" > "$WORK/msg-merge-product"
printf 'feat(yaml): report the byte span of each scalar\n\nPart of %s.\n' "$TICKET" > "$WORK/msg-keel-ticket"
printf 'Feature: Add spans\n' > "$WORK/msg-bad-subject"
expect_pass "a good commit message" -- conventions message "$WORK/msg-good"
expect_refusal "a commit message naming a product" "the commit message: a product name" -- conventions message "$WORK/msg-product"
expect_refusal "a commit message naming a consumer ticket" "the consumer identifier" -- conventions message "$WORK/msg-ticket"
expect_pass "a merge commit message" -- conventions message "$WORK/msg-merge"
expect_refusal "a merge commit message naming a product" "the commit message: a product name" -- \
  conventions message "$WORK/msg-merge-product"
expect_refusal "a commit body naming a Keel ticket" "remove plan identifiers" -- conventions message "$WORK/msg-keel-ticket"
expect_refusal "a commit message with a bad subject" "with a type from" -- conventions message "$WORK/msg-bad-subject"
printf 'feat(yaml): report the byte span of each scalar\n\nDone %s\n' "$EMOJI_TEXT" > "$WORK/msg-emoji"
expect_refusal "a commit body with an emoji" "the commit message: remove the emoji" -- conventions message "$WORK/msg-emoji"

# Pull requests, as CI describes them.
base="$(git rev-parse HEAD)"
git checkout --quiet -b feat/a-thing
echo "x" > docs/x.txt
git add docs/x.txt
git commit --quiet --no-gpg-sign -m "feat: add a thing"
headsha="$(git rev-parse HEAD)"
body=$'## Summary\n\nA thing.\n\n## Why\n\nPlan ticket: none\n\n## Test plan\n\nmake check'
expect_pass "a good pull request" -- env PR_TITLE="feat: add a thing" PR_BODY="$body" HEAD_REF=feat/a-thing \
  BASE_REF=main BASE_SHA="$base" HEAD_SHA="$headsha" scripts/conventions.sh pr
keel_body=$'## Summary\n\nA thing.\n\n## Why\n\nPlan ticket: '"$TICKET"$'\n\n## Test plan\n\nmake check'
expect_pass "a pull request naming its Keel ticket" -- env PR_TITLE="feat: add a thing" PR_BODY="$keel_body" \
  HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$headsha" scripts/conventions.sh pr
expect_refusal "pull request body naming a product" "the pull request body: a product name" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body"$'\n\nFor '"$PRODUCT" HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$headsha" \
  scripts/conventions.sh pr
expect_refusal "pull request body naming a consumer ticket" "the consumer identifier" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body"$'\n\nNeeded by '"$CONSUMER_TICKET" HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" \
  HEAD_SHA="$headsha" scripts/conventions.sh pr
expect_refusal "pull request without a test plan" "needs a '## Test plan' section" -- env PR_TITLE="feat: add a thing" \
  PR_BODY=$'## Summary\n\nA thing.\n\n## Why\n\nnone' HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$headsha" \
  scripts/conventions.sh pr
expect_refusal "pull request into another branch" "pull requests go into main" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body" HEAD_REF=feat/a-thing BASE_REF=release BASE_SHA="$base" HEAD_SHA="$headsha" scripts/conventions.sh pr
expect_pass "a dependabot pull request with its own body" -- env PR_TITLE="ci: bump actions/checkout from 6.1.0 to 6.2.0" \
  PR_BODY="Bumps actions/checkout." HEAD_REF=dependabot/github_actions/actions/checkout-6.2.0 BASE_REF=main \
  BASE_SHA="$base" HEAD_SHA="$headsha" scripts/conventions.sh pr
expect_refusal "a dependabot pull request with a bad title" "with a type from" -- env PR_TITLE="Bump actions/checkout" \
  PR_BODY="Bumps actions/checkout." HEAD_REF=dependabot/github_actions/actions/checkout-6.2.0 BASE_REF=main \
  BASE_SHA="$base" HEAD_SHA="$headsha" scripts/conventions.sh pr
echo "y" > docs/y.txt
git add docs/y.txt
git commit --quiet --no-gpg-sign -m "feat: add another thing" -m "Asked for by $PRODUCT."
expect_refusal "a commit body naming a product" "a commit message in" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body" HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$(git rev-parse HEAD)" \
  scripts/conventions.sh pr
git reset --quiet --hard HEAD~1
echo "y" > docs/y.txt
git add docs/y.txt
git commit --quiet --no-gpg-sign -m "feat: add another thing" -m "Part of $TICKET."
expect_refusal "a pull request commit body naming a Keel ticket" "a commit message in" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body" HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$(git rev-parse HEAD)" \
  scripts/conventions.sh pr
git reset --quiet --hard HEAD~1
echo "y" > docs/y.txt
git add docs/y.txt
git commit --quiet --no-gpg-sign -m "feat: add another thing" -m "Done $EMOJI_TEXT"
expect_refusal "a pull request commit body with an emoji" "remove the emoji" -- env PR_TITLE="feat: add a thing" \
  PR_BODY="$body" HEAD_REF=feat/a-thing BASE_REF=main BASE_SHA="$base" HEAD_SHA="$(git rev-parse HEAD)" \
  scripts/conventions.sh pr
# Dependabot's own capitalised subject passes on its branches only, and only in its exact form.
git checkout --quiet main
botref=dependabot/github_actions/main/actions/checkout-7.0.1
bot="ci: Bump actions/checkout from 6.1.0 to 7.0.1"
git checkout --quiet -b "$botref"
echo "x" > docs/x.txt
git add docs/x.txt
git commit --quiet --no-gpg-sign -m "$bot"
botsha="$(git rev-parse HEAD)"
expect_pass "a dependabot pull request with its capitalised subject" -- env PR_TITLE="$bot" PR_BODY="Bumps actions/checkout." \
  HEAD_REF="$botref" BASE_REF=main BASE_SHA="$base" HEAD_SHA="$botsha" scripts/conventions.sh pr
expect_refusal "dependabot's capitalised subject on another branch" "start the summary with a lowercase letter" -- \
  env PR_TITLE="$bot" PR_BODY="$body" HEAD_REF=ci/bump-checkout BASE_REF=main BASE_SHA="$base" HEAD_SHA="$botsha" \
  scripts/conventions.sh pr
for title in "ci: Bump actions/checkout to the newest release" "build: Bump actions/checkout from 6.1.0 to 7.0.1" \
  "ci: Bump actions/checkout from 6.1.0 to 7.0.1 and pin it" "ci: Update actions/checkout from 6.1.0 to 7.0.1"; do
  expect_refusal "a dependabot pull request titled '$title'" "start the summary with a lowercase letter" -- \
    env PR_TITLE="$title" PR_BODY="Bumps actions/checkout." HEAD_REF="$botref" BASE_REF=main BASE_SHA="$base" \
    HEAD_SHA="$botsha" scripts/conventions.sh pr
done
expect_refusal "dependabot's subject over the length cap" "keep it under 70 characters" -- \
  env PR_TITLE="ci: Bump actions/checkout from 6.1.0 to 7.0.1-with-a-very-long-prerelease-tag" \
  PR_BODY="Bumps actions/checkout." HEAD_REF="$botref" BASE_REF=main BASE_SHA="$base" HEAD_SHA="$botsha" \
  scripts/conventions.sh pr
git checkout --quiet main
reset_tree

# Size budgets: `make size` measures each product's Swift lines, blank and comment lines left out,
# and fails when one passes its budget.
expect_pass "the sizes are within budget" "$(printf '%-18s %14s %6d' "$PKG" "1/$BUDGET" 2)" -- scripts/size.sh
for i in $(seq 1 "$BUDGET"); do echo "let v$i = $i"; done > "Sources/$PKG/Big.swift"
printf '// a comment\n\n/* a block */\n' >> "Sources/$PKG/Big.swift"
expect_refusal "a product over its budget" \
  "size: $PKG has $((BUDGET + 1)) source lines, over its budget of $BUDGET" -- scripts/size.sh
expect_refusal "the report marks it" \
  "$(printf '%s %6d  +%d / +0  over budget' "$((BUDGET + 1))/$BUDGET" 2 "$BUDGET")" -- scripts/size.sh HEAD
reset_tree
expect_refusal "an unknown ref" "size: no commit no-such-ref" -- scripts/size.sh no-such-ref

# The API-break check, against a clone with a stand-in for swift that records its arguments and
# answers as SwiftPM's diagnosis does.
API="$WORK/api"
git clone --quiet "$REPO" "$API"
git -C "$API" config user.name "Conventions Test"
git -C "$API" config user.email "test@example.invalid"
mkdir -p "$WORK/bin"
cat > "$WORK/bin/swift" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$STUB_ARGS"
printf '%s\n' "$STUB_OUT"
exit "$STUB_STATUS"
STUB
chmod +x "$WORK/bin/swift"
# api_break <dir> <status> <output>: runs the check in <dir> with the stand-in answering so.
api_break() {
  (cd "$1" && SWIFT="$WORK/bin/swift" STUB_ARGS="$WORK/swift-args" STUB_STATUS="$2" STUB_OUT="$3" scripts/api-break.sh)
}
tag_api() { git -C "$API" -c tag.gpgSign=false tag -a "$1" -m "$1"; }
commit_api() { git -C "$API" add --all && git -C "$API" commit --quiet --no-gpg-sign -m "$1"; }
NO_BREAK="No breaking changes detected in $PKG"
BREAK=$'1 breaking change detected in '"$PKG"$':\n  API breakage: func two() has been removed'
BUILD_ERROR=$'error: Build failed'
# The cases below start from a history without a manifest, which this repository's tree has, and
# a changelog that announces nothing, whatever this repository's own Unreleased section holds.
git -C "$API" rm --quiet Package.swift
printf '# Changelog\n\n## Unreleased\n' > "$API/CHANGELOG.md"
commit_api "build: remove the manifest"
expect_pass "no manifest skips the check" "skipped, the repository has no Package.swift" -- api_break "$API" 1 "$BREAK"
printf '%s\n  platforms: [.macOS(.v15)]\n)\n' "$MANIFEST_HEAD" > "$API/Package.swift"
commit_api "build: add the manifest"
expect_pass "no release tag skips the check" "skipped, no release tag" -- api_break "$API" 1 "$BREAK"
git -C "$API" -c tag.gpgSign=false tag -a v0.1.0 -m v0.1.0 HEAD~1
expect_pass "a tag without a manifest skips the check" "the last release tag v0.1.0 has no Package.swift" -- \
  api_break "$API" 1 "$BREAK"
tag_api v0.2.0
echo "notes" > "$API/docs/notes.txt"
commit_api "docs: add notes"
expect_pass "no break passes" "no breaking change since v0.2.0" -- api_break "$API" 0 "$NO_BREAK"
# A git hook sets GIT_DIR and GIT_INDEX_FILE; here they name a repository without the tag, and the
# check still finds it in the folder it runs in.
api_break_in_hook() { GIT_DIR="$REPO/.git" GIT_INDEX_FILE="$REPO/.git/index" api_break "$@"; }
expect_pass "the hook's git variables are ignored" "no breaking change since v0.2.0" -- \
  api_break_in_hook "$API" 0 "$NO_BREAK"
if [ "$(cat "$WORK/swift-args")" != "package diagnose-api-breaking-changes v0.2.0" ]; then
  fail "the diagnosis ran as '$(cat "$WORK/swift-args")', not against the last tag v0.2.0"
fi
# The clone carries this repository's own changelog, whose Unreleased section may announce a break.
printf '# Changelog\n\n## Unreleased\n\n## 0.2.0\n' > "$API/CHANGELOG.md"
expect_refusal "an unannounced break" "a public API break since v0.2.0 that CHANGELOG.md does not announce" -- \
  api_break "$API" 1 "$BREAK"
expect_refusal "a diagnosis that fails is not a pass" "the diagnosis against v0.2.0 failed" -- api_break "$API" 1 "$BUILD_ERROR"
printf '# Changelog\n\n## Unreleased\n\n### Breaking\n\n## 0.2.0\n\n### Breaking\n\n- An older break.\n' > "$API/CHANGELOG.md"
expect_refusal "a Breaking heading without an entry" "does not announce" -- api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n### Added\n\n- A thing.\n\n## 0.2.0\n\n### Breaking\n\n- An older break.\n' > "$API/CHANGELOG.md"
expect_refusal "a Breaking entry of an older release" "does not announce" -- api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n### Breaking\n\n- `two()` is removed: call `one()` twice.\n' > "$API/CHANGELOG.md"
expect_pass "an announced break passes" "is announced in CHANGELOG.md" -- api_break "$API" 1 "$BREAK"
# Between the release pull request and its tag, the newest release section announces the break,
# when no tag has its version yet and the version is a breaking one after the last tag.
ANNOUNCED=$'### Breaking\n\n- `two()` is removed: call `one()` twice.\n'
printf '# Changelog\n\n## Unreleased\n\n## 0.3.0 - 2026-01-02\n\n%s\n## 0.2.0\n' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_pass "a break announced by the release being prepared" "Breaking entries of 0.3.0, the release being prepared" -- \
  api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n## 1.0.0\n\n%s' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_pass "1.0 is a breaking version after 0.x" "Breaking entries of 1.0.0" -- api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n## 0.2.1 - 2026-01-02\n\n%s\n## 0.2.0\n' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_refusal "a break announced by a patch release" "0.2.1 is not a breaking version after it" -- \
  api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n## 0.3.0\n\n### Added\n\n- A thing.\n\n## 0.2.5\n\n%s' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_refusal "a Breaking entry below the newest release section" "does not announce" -- api_break "$API" 1 "$BREAK"
commit_api "docs: announce the break"
tag_api v1.0.0
printf '# Changelog\n\n## Unreleased\n\n## 1.1.0\n\n%s\n## 1.0.0\n' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_refusal "from 1.0 a minor release is not a breaking version" "1.1.0 is not a breaking version after it" -- \
  api_break "$API" 1 "$BREAK"
printf '# Changelog\n\n## Unreleased\n\n## 2.0.0\n\n%s\n## 1.0.0\n' "$ANNOUNCED" > "$API/CHANGELOG.md"
expect_pass "from 1.0 a major release is a breaking version" "Breaking entries of 2.0.0" -- api_break "$API" 1 "$BREAK"
git clone --quiet --depth 1 "file://$API" "$WORK/api-shallow"
expect_refusal "a shallow clone fails" "the clone is shallow" -- api_break "$WORK/api-shallow" 0 "$NO_BREAK"

if [ "$failures" -gt 0 ]; then
  echo "conventions-test: $failures of $cases cases failed" >&2
  exit 1
fi
echo "conventions-test: $cases cases passed"
