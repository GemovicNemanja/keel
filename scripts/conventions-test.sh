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
# The pre-commit hook runs this test with GIT_DIR, GIT_INDEX_FILE and the like pointing at the
# repository being committed, where `git init` and `git config` below would rewrite its
# configuration and index. Every git command here acts on the copy only: those variables go, and
# the test stops before writing anything while git still sees a repository around the copy.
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

# A well-formed package, so the baseline holds Swift for the code checks to read.
PKG=KeelSample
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
plant "allowlist word not denied" "is not in scripts/domain-words.txt" \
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

# What passes: the floor alone, an allowlisted word in its file, unsafe code with its SAFETY
# comment, a domain word in spec prose, and a Keel ticket ID in the plan.
printf '%s\n  platforms: [.macOS(.v15)]\n)\n' "$MANIFEST_HEAD" > Package.swift
printf 'let protein = 1\n' > "Sources/$PKG/Allowed.swift"
echo "protein Sources/$PKG/Allowed.swift a reviewed exception for this test" >> scripts/domain-words-allow.txt
printf '// SAFETY: the value is never mutated after init.\nfinal class B: @unchecked Sendable {}\n' > "Sources/$PKG/B.swift"
mkdir -p spec/sample && printf '# Sample\n\nProse may name a workout as an example.\n' > spec/sample/README.md
echo "Keel's own $TICKET is planned here." >> PLAN.md
expect_pass "the floor, an allowlisted word, documented unsafe code, prose and a Keel ticket pass" -- conventions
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
git checkout --quiet main
reset_tree

if [ "$failures" -gt 0 ]; then
  echo "conventions-test: $failures of $cases cases failed" >&2
  exit 1
fi
echo "conventions-test: $cases cases passed"
