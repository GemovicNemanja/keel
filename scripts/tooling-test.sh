#!/usr/bin/env bash
# Tests tooling/ and Keel's own scripts/merge-pr.sh (`make test-scripts`, part of `make test`)
# against throwaway repositories: a Keel clone with a release tag, a repository that vendors it with
# an invented product file, a bare mirror, and a repository with Keel's own pre-commit hook. Each
# check gets a planted violation and must refuse it; the export is compared with the tree it must
# write, file by file. gh and gitleaks are stand-ins on PATH, so nothing reaches the network. Text
# the repository's own checks refuse is put together at run time, because this file is checked by
# them.
set -euo pipefail
export LC_ALL=C

SRC="$(git rev-parse --show-toplevel)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/keel-tooling-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# A git hook that keeps GIT_DIR and the like could run this test with them pointing at the
# repository being committed (the pre-commit hooks drop them); every git command here acts on the
# throwaway repositories only.
unset $(git rev-parse --local-env-vars)
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME="Tooling Test" GIT_AUTHOR_EMAIL="test@example.invalid"
export GIT_COMMITTER_NAME="Tooling Test" GIT_COMMITTER_EMAIL="test@example.invalid"
unset KEEL_ROOT CI
# Every temporary folder the scripts make goes under the test's own, so nothing outlives it.
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR"

failures=0
cases=0
fail() { echo "tooling-test: FAIL $*" >&2; failures=$((failures + 1)); }

# expect_refusal <name> <expected text> -- <command...>
expect_refusal() {
  local name="$1" expected="$2" out
  shift 3
  cases=$((cases + 1))
  if out="$("$@" 2>&1)"; then
    fail "$name: passed, expected a refusal naming \"$expected\""
  elif [[ "$out" != *"$expected"* ]]; then
    fail "$name: refused without \"$expected\":"$'\n'"$out"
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

commit() { git add --all && git commit --quiet --no-gpg-sign -m "$1"; }

# Stand-ins for gh and gitleaks. gh answers from FAKE_* variables and logs what it was asked;
# gitleaks finds a secret only in a file named leaked.txt.
BIN="$WORK/bin"
mkdir -p "$BIN"
cat > "$BIN/gh" <<'EOF'
#!/usr/bin/env bash
echo "gh $*" >> "${FAKE_LOG:-/dev/null}"
case "$1 $2" in
  "auth token") [ "$6" = "${FAKE_ACCOUNT:-}" ] && echo token || exit 1 ;;
  "api user") echo "${FAKE_LOGIN:-}" ;;
  "pr view") printf '%s\n' "$FAKE_PR" ;;
  "pr checks") printf '%s\n' "$FAKE_CHECKS" ;;
  "pr merge") ;;
  *) echo "gh: $*" ;;
esac
EOF
cat > "$BIN/gitleaks" <<'EOF'
#!/usr/bin/env bash
dir="${!#}"
if find "$dir" -name leaked.txt | grep -q .; then echo "gitleaks: a secret in leaked.txt"; exit 1; fi
EOF
chmod +x "$BIN/gh" "$BIN/gitleaks"
export PATH="$BIN:$PATH"

# --- A Keel clone with releases --------------------------------------------------------------
KEEL="$WORK/keel"
mkdir -p "$KEEL"
(cd "$SRC" && tar -cf - tooling) | (cd "$KEEL" && tar -xf -)
cd "$KEEL"
git init --quiet -b main
commit "chore: tooling"
git tag -a v0.1.0 -m "v0.1.0"
git tag v0.2.0
KEEL_COMMIT="$(git rev-parse HEAD)"

# --- The product file --------------------------------------------------------------------------
cd "$WORK"
cases=$((cases + 1))
samples="$WORK/samples"
mkdir -p "$samples"
perl -MJSON::PP -e '
  my $m = JSON::PP->new->decode(do { local $/; open my $f, "<", $ARGV[0] or die; <$f> });
  for my $c (@{ $m->{cases} }) {
    mkdir "$ARGV[1]/$c->{name}" or die;
    open my $o, ">", "$ARGV[1]/$c->{name}/sample.keel.json" or die;
    print $o JSON::PP->new->canonical->encode($c->{input}{json});
    print(($c->{expected}{valid} ? "valid" : "invalid") . " $c->{name}\n");
  }' "$SRC/spec/update/fixtures/product.json" "$samples" > "$samples/list"
while read -r outcome name; do
  if KEEL_ROOT="$samples/$name" "$KEEL/tooling/product.sh" check 2>/dev/null; then got=valid; else got=invalid; fi
  [ "$got" = "$outcome" ] || fail "the product reader finds the schema sample $name $got, the schema $outcome"
done < "$samples/list"

# --- The state register's reader, over its schema's samples -----------------------------------
cases=$((cases + 1))
registers="$WORK/registers"
mkdir -p "$registers"
perl -MJSON::PP -e '
  my $m = JSON::PP->new->decode(do { local $/; open my $f, "<", $ARGV[0] or die; <$f> });
  for my $c (@{ $m->{cases} }) {
    open my $o, ">", "$ARGV[1]/$c->{name}.json" or die;
    print $o JSON::PP->new->canonical->encode($c->{input}{json});
    print(($c->{expected}{valid} ? "valid" : "invalid") . " $c->{name}\n");
  }' "$SRC/spec/state-register/fixtures/state-register.json" "$registers" > "$registers/list"
while read -r outcome name; do
  if perl -I"$KEEL/tooling/lib" -MKeelTooling -e 'KeelTooling::state_register($ARGV[0])' "$registers/$name.json" 2>/dev/null; then
    got=valid
  else
    got=invalid
  fi
  [ "$got" = "$outcome" ] || fail "the register reader finds the schema sample $name $got, the schema $outcome"
done < "$registers/list"

mkdir -p "$WORK/two" && echo '{}' > "$WORK/two/a.keel.json" && echo '{}' > "$WORK/two/b.keel.json"
expect_refusal "two product files" "holds 2 product files" -- env KEEL_ROOT="$WORK/two" "$KEEL/tooling/product.sh" check
mkdir -p "$WORK/none"
expect_refusal "no product file" "no product file" -- env KEEL_ROOT="$WORK/none" "$KEEL/tooling/product.sh" check
expect_refusal "a product file that is no JSON" "is not valid JSON" -- \
  sh -c "mkdir -p '$WORK/bad' && echo '{' > '$WORK/bad/x.keel.json' && KEEL_ROOT='$WORK/bad' '$KEEL/tooling/product.sh' check"
mkdir -p "$WORK/number"
printf '{"formatVersion":1,"name":"Example","repository":{"account":7,"branches":{"protected":"main"},"rules":"r"}}\n' \
  > "$WORK/number/x.keel.json"
expect_refusal "a number where the product file needs a string" "at /repository/account: write a string" -- \
  env KEEL_ROOT="$WORK/number" "$KEEL/tooling/product.sh" check

# --- A repository that vendors the tooling ----------------------------------------------------
APP="$WORK/app"
MIRROR="$WORK/mirror.git"
git init --quiet --bare -b main "$MIRROR"
git init --quiet --bare -b main "$WORK/origin.git"
mkdir -p "$APP"
cd "$APP"
git init --quiet -b main
git remote add origin "$WORK/origin.git"

write_product() {
  local integration="${1:-}" branches='{ "protected": "main" }'
  [ -z "$integration" ] || branches="{ \"protected\": \"main\", \"integration\": \"$integration\" }"
  cat > example.keel.json <<EOF
{
  "formatVersion": 1,
  "name": "Example",
  "repository": { "account": "example-owner", "branches": $branches, "rules": "scripts/conventions.rules" },
  "public": {
    "manifest": "scripts/public/manifest",
    "mirror": "$MIRROR",
    "issues": "https://github.com/example-owner/example-dev/issues",
    "otherRepositories": ["Upstream"],
    "unlinked": ["prototypes/"],
    "mentions": [{ "pattern": "(?<![\\\\w/.-])prototypes/", "allowedIn": ["spec/"] }],
    "words": ["example-dev"],
    "emailDomains": ["example.net"],
    "records": "spec/decisions/",
    "changelog": "CHANGELOG.md",
    "author": { "name": "Example Owner", "email": "owner@example.invalid" }
  }
}
EOF
}
write_product

expect_pass "the product file reads" -- "$KEEL/tooling/product.sh" check
expect_pass "a key's default: the heads beside the manifest" "scripts/public" -- "$KEEL/tooling/product.sh" get public.heads
expect_pass "a key's default: the overlay" "public" -- "$KEEL/tooling/product.sh" get public.overlay
expect_pass "a key's default: the trailer" "Example-Release" -- "$KEEL/tooling/product.sh" get public.trailer
expect_pass "a list key" "prototypes/" -- "$KEEL/tooling/product.sh" get public.unlinked

# --- sync.sh -----------------------------------------------------------------------------------
expect_pass "sync vendors a release" "matches its SHA256SUMS" -- "$KEEL/tooling/sync.sh" 0.1.0 "$APP"
cases=$((cases + 1))
[ "$(cat scripts/keel/VERSION)" = "0.1.0 $KEEL_COMMIT" ] || fail "VERSION names the version and its commit"
(cd scripts/keel && find . -type f ! -name SHA256SUMS | sed 's|^\./||' | sort) > "$WORK/vendored"
cut -c 67- scripts/keel/SHA256SUMS > "$WORK/listed"
cmp -s "$WORK/vendored" "$WORK/listed" || fail "SHA256SUMS lists every vendored file, sorted"
cmp -s "$SRC/tooling/repo/conventions.sh" scripts/keel/repo/conventions.sh || fail "the vendored runner is the release's"
[ -x scripts/keel/public/export.sh ] || fail "a vendored script keeps its mode"
expect_pass "a vendored copy verifies" -- scripts/keel/sync.sh --verify
expect_refusal "a vendored copy with an edited file" "scripts/keel/repo/gh.sh differs from the vendored copy" -- \
  sh -c 'echo "# edited" >> scripts/keel/repo/gh.sh && scripts/keel/sync.sh --verify'
expect_refusal "vendoring into the Keel clone" "the root is the Keel clone itself" -- "$KEEL/tooling/sync.sh" 0.1.0 "$KEEL"
expect_refusal "a lightweight tag" "no annotated tag v0.2.0" -- "$KEEL/tooling/sync.sh" 0.2.0 "$APP"
expect_refusal "an unknown version" "no annotated tag v9.9.9" -- "$KEEL/tooling/sync.sh" 9.9.9 "$APP"
expect_refusal "a version with its v" "without the v" -- "$KEEL/tooling/sync.sh" v0.1.0 "$APP"
expect_refusal "a vendored copy outside Keel" "give --from" -- scripts/keel/sync.sh 0.1.0
expect_pass "a vendored copy syncs from a named clone" -- scripts/keel/sync.sh --from "$KEEL" 0.1.0

mkdir -p scripts/public public docs history prototypes spec/decisions spec/area/fixtures modules/core/Tests
cat > scripts/conventions.rules <<'EOF'
# The rule file of the throwaway repository.
types feat fix docs chore
ids '\bTASK-[0-9]+\b'
require docs/guide.md
require-in modules/*/ RULES.md
symlink LINK.md RULES.md
cap 6 docs/guide.md
line-cap 80 modules/*/RULES.md
size-cap 4096 ** ! scripts/keel/
refuse conflict **
refuse emoji ** ! history/
refuse ids ** ! PLAN.md history/ **/fixtures/**
refuse home ** ! history/
refuse whitespace ** ! **/fixtures/**
refuse json **.json
refuse links **.md ! history/
refuse domain modules/** spec/** ! **/fixtures/**
refuse trap modules/**.swift ! **/Tests/**
refuse test-home **/Tests/**
safety modules/**.swift
domain-words scripts/words.txt scripts/words-allow.txt
single-home scripts/facts.tsv ** ! history/
decisions spec/decisions/
manifests spec/
check scripts/extra-check.sh
EOF
printf '# Words the throwaway repository keeps out of code.\ngizmo\n' > scripts/words.txt
printf '# Reviewed exceptions.\ngizmo spec/area/README.md the area names one on purpose\n' > scripts/words-allow.txt
printf '(?i)\\bten workers\\b\tdocs/guide.md\n' > scripts/facts.tsv
cat > scripts/extra-check.sh <<'EOF'
#!/usr/bin/env bash
# Refuses a file named forbidden.txt.
if tr '\0' '\n' | grep -qx forbidden.txt; then echo "extra: forbidden.txt" >&2; exit 1; fi
EOF
chmod +x scripts/extra-check.sh
printf '# Guide\n\nAt most ten workers.\n' > docs/guide.md
printf '# Rules\n\nThe module rules.\n' > modules/core/RULES.md
ln -s RULES.md modules/core/LINK.md
printf '/// One.\nfunc one() -> Int { 1 }\n// SAFETY: the pointer outlives the call.\nlet p: UnsafePointer<Int>? = nil\n' > modules/core/One.swift
printf 'import Testing\n\n@Test func one() { fatalError("allowed in tests") }\n' > modules/core/Tests/OneTests.swift
printf '# Area\n\nCases: `cases.json`. The gizmo table:\n\n| gizmo | yes |\n' > spec/area/README.md
printf '{"cases": ["TASK-1"]}\n' > spec/area/fixtures/cases.json
printf '# Decisions\n\n| [0001](0001-first.md) | First |\n' > spec/decisions/README.md
printf '# 0001 First\n\nRecorded; it cites PLAN.md §2.\n' > spec/decisions/0001-first.md
printf '# Old notes\n\nTASK-7 was here, and so were ten workers.\n' > history/notes.md
printf 'check:\n\t@echo checked\n' > Makefile
commit "chore: baseline"
git push --quiet origin main

conventions() { scripts/keel/repo/conventions.sh "$@"; }
reset_tree() { git reset --quiet --hard; git clean --quiet -fd; }
plant() {
  local name="$1" expected="$2"
  shift 2
  "$@"
  expect_refusal "$name" "$expected" -- conventions
  reset_tree
}

expect_pass "the baseline passes" -- conventions

EMOJI_TEXT="$(printf '\xf0\x9f\x98\x80')"
HOME_PATH="/Us""ers/someone"
plant "a modified vendored file" "scripts/keel/repo/gh.sh differs from the vendored copy" \
  sh -c 'echo "# edited" >> scripts/keel/repo/gh.sh'
plant "a file added to the vendored copy" "scripts/keel/extra.sh is not in the vendored copy" \
  sh -c 'echo "echo" > scripts/keel/extra.sh'
plant "a vendored file removed" "scripts/keel/public/check.sh is missing" \
  rm scripts/keel/public/check.sh
plant "the hash list removed with an edit" "scripts/keel/SHA256SUMS is missing" \
  sh -c 'rm scripts/keel/SHA256SUMS && echo "# edited" >> scripts/keel/repo/gh.sh'
plant "a required file missing" "docs/guide.md: missing" rm docs/guide.md
plant "a folder without its file" "modules/extra/RULES.md: missing" \
  sh -c 'mkdir -p modules/extra && echo x > modules/extra/a.txt'
plant "a missing symlink" "modules/core/LINK.md: must be a symlink to RULES.md" rm modules/core/LINK.md
plant "a file where the symlink goes" "must be a symlink to RULES.md, with the rules in RULES.md" \
  sh -c 'rm modules/core/LINK.md && echo x > modules/core/LINK.md'
plant "over a line count cap" "over its cap of 6" sh -c 'printf "a\nb\nc\nd\n" >> docs/guide.md'
plant "over the line cap" "over the line cap of 80" sh -c 'printf -- "- %090d\n" 0 >> modules/core/RULES.md'
plant "over the size cap" "larger than 4 KB" sh -c 'head -c 5000 /dev/zero | tr "\0" a > docs/big.txt'
plant "a conflict marker" "a merge conflict marker" sh -c 'printf "<<<<<<< HEAD\n" >> docs/guide.md'
plant "an emoji" "remove the emoji" sh -c "echo 'A $EMOJI_TEXT here' >> docs/guide.md"
expect_pass "an emoji where the rule leaves it out" -- \
  sh -c "echo 'A $EMOJI_TEXT here' >> history/notes.md && scripts/keel/repo/conventions.sh"
reset_tree
plant "a plan identifier" 'remove the plan identifier "TASK-3"' sh -c 'echo "Done in TASK-3." >> docs/guide.md'
plant "a home path" "an absolute home path" sh -c "echo 'See $HOME_PATH/x.' >> docs/guide.md"
plant "trailing whitespace" "trailing whitespace" sh -c 'printf "text  \n" >> docs/guide.md'
plant "a carriage return" "a carriage return" sh -c 'printf "text\r\n" >> docs/guide.md'
plant "invalid JSON" "not valid JSON" sh -c 'echo "{" > docs/data.json'
plant "a broken link" "links to gone.md, which does not exist" sh -c 'echo "[x](gone.md)" >> docs/guide.md'
plant "a domain word in code" 'the domain word "gizmos"' sh -c 'echo "let gizmos = 1" >> modules/core/One.swift'
plant "a domain word in a spec table" 'the domain word "gizmo"' \
  sh -c 'mkdir -p spec/other && printf "# Other\n\n| gizmo |\n" > spec/other/README.md'
plant "a trap outside tests" '"fatalError(" outside tests' sh -c 'echo "func f() { fatalError(\"x\") }" >> modules/core/One.swift'
plant "a home folder in a test" "a home folder in a test" \
  sh -c 'echo "let home = NSHomeDirectory()" >> modules/core/Tests/OneTests.swift'
plant "unsafe code without SAFETY" '"unsafeBitCast" needs a // SAFETY: comment' \
  sh -c 'echo "let x = unsafeBitCast(1, to: Int.self)" >> modules/core/One.swift'
plant "a fact outside its home" "states a fact whose one home is docs/guide.md" \
  sh -c 'echo "Run ten workers." > docs/other.md'
plant "a record without an index row" "has no row in the spec/decisions/README.md index" \
  sh -c 'echo "# 0002 Second" > spec/decisions/0002-second.md'
plant "an index row without a record" "the index names record 0009, which has no file" \
  sh -c 'echo "| [0009](0009-gone.md) | Gone |" >> spec/decisions/README.md'
plant "a manifest its README does not name" "spec/area/fixtures/more.json: is not listed in spec/area/README.md" \
  sh -c 'echo "{}" > spec/area/fixtures/more.json'
plant "a case conflict" "differs only in case" \
  sh -c 'git update-index --add --cacheinfo "100644,$(git hash-object -w docs/guide.md),docs/Guide.md"'
plant "the repository's own check" "extra: forbidden.txt" sh -c 'echo x > forbidden.txt'
plant "an unknown verb" '"forbid" is no verb of the rule file' sh -c 'echo "forbid **" >> scripts/conventions.rules'
plant "an unknown check" '"tabs" is no check' sh -c 'echo "refuse tabs **" >> scripts/conventions.rules'
plant "a rule line without its arguments" "write cap <number> <pattern>..." sh -c 'echo "cap 5" >> scripts/conventions.rules'
plant "a check line without its script" "write check <script>" sh -c 'echo "check" >> scripts/conventions.rules'
plant "a missing rule file" "the rule file scripts/conventions.rules is missing" rm scripts/conventions.rules

# The state register and the shared rule texts, on a branch of their own so the trees later cases
# compare stay as they are.
git checkout --quiet -b chore/state
sed -n '/file-over-app: begin/,/file-over-app: end/p' scripts/keel/repo/rules/file-over-app.md > "$WORK/block"
{ printf '# Rules\n\n## Principles\n\n'; cat "$WORK/block"; printf '\nMore rules.\n'; } > AGENTS.md
cat > spec/state.json <<'EOF'
{
  "formatVersion": 1,
  "allowedClasses": ["rebuildable", "disposable"],
  "places": { "support": "The app's support folder" },
  "entries": [
    {
      "name": "index",
      "where": "<support>/index.db",
      "class": "rebuildable",
      "reason": ["cache"],
      "altered": "rebuilt",
      "onLoss": "Rebuilt from the files",
      "record": "spec/decisions/0001-first.md",
      "spec": "docs/guide.md",
      "writers": ["modules/core/Store.swift"]
    }
  ],
  "system": [
    { "name": "login item", "what": "Registered", "uninstall": "Unregistered", "record": "spec/decisions/0001-first.md", "writers": [] }
  ]
}
EOF
printf '# Calls that create persistent state.\n\\bopenStore\\(\n' > scripts/state-patterns.txt
printf '/// Opens the index.\n// state: index\nfunc open() { openStore("index.db") }\nfunc close() { openStore("index.db") }  // state: index\n' \
  > modules/core/Store.swift
printf 'state-register spec/state.json spec/decisions/ scripts/state-patterns.txt modules/** ! **/Tests/**\nrule-text AGENTS.md file-over-app\n' \
  >> scripts/conventions.rules
commit "chore: register the state"
expect_pass "a register, its tags and the shared rule pass" -- conventions

STATE_CALL='func again() { openStore("x") }'
second_record() {
  echo "# 0002 Second" > spec/decisions/0002-second.md
  perl -pi -e 's{"record": "spec/decisions/0001-first.md",$}{"record": "spec/decisions/0002-second.md",}' spec/state.json
}
plant "an untagged call that creates state" "modules/core/Store.swift:5: creates persistent state without a state: <entry> tag" \
  sh -c "echo '$STATE_CALL' >> modules/core/Store.swift"
plant "a tag naming no entry" 'the tag names "thumbnails", which spec/state.json does not list' \
  sh -c "printf '// state: thumbnails\n%s\n' '$STATE_CALL' >> modules/core/Store.swift"
plant "a tag outside its entry's writers" 'writes "index", but none of its writers in spec/state.json matches modules/core/Other.swift' \
  sh -c "printf '// state: index\n%s\n' '$STATE_CALL' > modules/core/Other.swift"
plant "a tag naming an entry without writers" 'writes "login item", but none of its writers' \
  sh -c "printf '%s  // state: login item\n' '$STATE_CALL' >> modules/core/Store.swift"
expect_pass "an untagged call outside the code the register covers" -- \
  sh -c "echo '$STATE_CALL' > modules/core/Tests/StoreTests.swift && scripts/keel/repo/conventions.sh"
reset_tree
plant "a class the register does not allow" "the class authoritative is not in allowedClasses" \
  perl -pi -e 's/"class": "rebuildable"/"class": "authoritative"/; s/"cache"/"trust"/' spec/state.json
plant "an authoritative entry kept as a cache" "an authoritative entry's reasons are trust, secret or history" \
  perl -pi -e 's/"class": "rebuildable"/"class": "authoritative"/' spec/state.json
plant "a record that does not exist" "the record spec/decisions/0009-gone.md is no decision record in spec/decisions/" \
  perl -pi -e 's{"record": "spec/decisions/0001-first.md",$}{"record": "spec/decisions/0009-gone.md",}' spec/state.json
plant "a record outside the decisions folder" "the record docs/guide.md is no decision record in spec/decisions/" \
  perl -pi -e 's{"record": "spec/decisions/0001-first.md",$}{"record": "docs/guide.md",}' spec/state.json
plant "a record without an index row" "the record spec/decisions/0002-second.md has no row" second_record
plant "a place the register does not declare" "where starts at <caches>, which places does not declare" \
  perl -pi -e 's/<support>/<caches>/' spec/state.json
plant "two entries with one name" '"index" names another entry too' \
  perl -pi -e 's/"login item"/"index"/' spec/state.json
plant "a writer that matches no file" "the writer modules/core/Gone.swift matches no file" \
  perl -pi -e 's{modules/core/Store.swift}{modules/core/Gone.swift}' spec/state.json
plant "a spec that does not exist" "the spec docs/gone.md does not exist" \
  perl -pi -e 's{"spec": "docs/guide.md"}{"spec": "docs/gone.md"}' spec/state.json
plant "a register out of shape" 'spec/state.json at /entries/0: needs "onLoss"' \
  perl -ni -e 'print unless /"onLoss"/' spec/state.json
plant "a missing register" "the state register spec/state.json is missing" rm spec/state.json
plant "a missing patterns file" "the patterns file scripts/state-patterns.txt is missing" rm scripts/state-patterns.txt
plant "a pattern that does not compile" "scripts/state-patterns.txt:3: not a Perl pattern" \
  sh -c 'echo "openStore(" >> scripts/state-patterns.txt'
plant "a state-register line without its arguments" "write state-register <register> <decisions folder>" \
  sh -c 'echo "state-register spec/state.json" >> scripts/conventions.rules'
plant "a register present but no JSON" "spec/state.json is not valid JSON" sh -c 'echo "{" > spec/state.json'
# The register is optional: a repository that keeps none says so and passes, with a note.
expect_pass "a repository that keeps no register" "this repository keeps no state register" -- \
  sh -c 'rm spec/state.json && perl -pi -e "s/^state-register .*/state-register none/" scripts/conventions.rules &&
    scripts/keel/repo/conventions.sh'
reset_tree
plant "a state-register none line with more arguments" "write state-register none alone" \
  perl -pi -e 's/^state-register .*/state-register none spec\/state.json/' scripts/conventions.rules
plant "a shared rule block that differs by one byte" "AGENTS.md:6: differs from the shared rule file-over-app" \
  perl -pi -e 's/^(\*\*File over app\.\*\* The person)/$1s/' AGENTS.md
plant "a shared rule block with a line added" \
  "differs from the shared rule file-over-app; copy the block from scripts/keel/repo/rules/file-over-app.md byte for byte" \
  perl -pi -e 'print "An extra line.\n" if /file-over-app: end/' AGENTS.md
plant "a shared rule block without its end" 'holds no block from "<!-- file-over-app: begin -->" to "<!-- file-over-app: end -->"' \
  perl -ni -e 'print unless /file-over-app: end/' AGENTS.md
plant "a shared rule block given twice" "holds the file-over-app block more than once" \
  sh -c "cat '$WORK/block' >> AGENTS.md"
plant "a file without the shared rule" "AGENTS.md: missing; the rule file requires the shared rule file-over-app" rm AGENTS.md
plant "an unknown shared rule" '"no-such-rule" is no shared rule of this tooling' \
  sh -c 'echo "rule-text AGENTS.md no-such-rule" >> scripts/conventions.rules'
git checkout --quiet main
git branch --quiet -D chore/state

# Commit subjects, messages and branches.
expect_pass "a subject" -- conventions subject "feat(core): add a thing"
expect_refusal "an unknown type" "with a type from feat, fix, docs, chore" -- conventions subject "perf: speed it up"
expect_refusal "a capital summary" "start the summary with a lowercase letter" -- conventions subject "fix: Add it"
expect_refusal "a trailing period" "drop the trailing period" -- conventions subject "fix: add it."
expect_refusal "a long subject" "keep it under 70 characters" -- conventions subject "fix: $(printf 'a%.0s' $(seq 1 70))"
expect_refusal "an emoji in a subject" "remove the emoji" -- conventions subject "fix: add $EMOJI_TEXT"
expect_refusal "a plan identifier in a subject" "remove plan identifiers" -- conventions subject "fix: close TASK-4"
expect_pass "a branch" -- conventions branch "feat/add-thing"
expect_refusal "a branch out of shape" "name topic branches" -- conventions branch "feature/Add_Thing"
expect_refusal "a plan identifier in a branch" "remove plan identifiers" -- conventions branch "fix/task-4"
printf 'fix: add it\n\nCloses TASK-9.\n# a comment git drops\n' > "$WORK/msg"
expect_refusal "a plan identifier in a message body" "the commit message: remove plan identifiers" -- conventions message "$WORK/msg"
printf "Merge branch 'x' into main\n" > "$WORK/msg"
expect_pass "a merge commit's message" -- conventions message "$WORK/msg"
printf '| `feat` | a capability |\n| `fix` | a bug |\n' > docs/types.md
sed -i.bak 's/^types feat fix docs chore$/types-table docs\/types.md/' scripts/conventions.rules && rm scripts/conventions.rules.bak
expect_refusal "types from a table" "with a type from feat, fix" -- conventions subject "docs: write it"
reset_tree

# Pull requests and the branch flow.
BODY=$'## Summary\n\nIt.\n\n## Why\n\nPlan ticket: none\n\n## Test plan\n\nRan it.\n'
git checkout --quiet -b feat/topic
echo "more" >> docs/other.txt
commit "feat: add more"
TOPIC_SHA="$(git rev-parse HEAD)"
git checkout --quiet main
BASE_SHA="$(git rev-parse main)"
pr() { env PR_TITLE="$1" PR_BODY="$2" HEAD_REF="$3" BASE_REF="$4" BASE_SHA="$BASE_SHA" HEAD_SHA="$TOPIC_SHA" scripts/keel/repo/conventions.sh pr; }
expect_pass "a pull request into the protected branch" -- pr "feat: add more" "$BODY" feat/topic main
expect_refusal "a pull request into another branch" "pull requests go into main, not dev" -- pr "feat: add more" "$BODY" feat/topic dev
expect_refusal "a body without its sections" "needs a '## Test plan' section" -- pr "feat: add more" $'## Summary\n\n## Why\n' feat/topic main
expect_pass "a dependabot pull request without the sections" -- pr "chore: bump it" "Bumps it." dependabot/actions/x main
git checkout --quiet -b feat/bad-subject
echo "bad" >> docs/other.txt
commit "Add it."
BAD_SHA="$(git rev-parse HEAD)"
git checkout --quiet main
expect_refusal "a commit subject in the pull request" "'Add it.': write <type>(<optional-scope>): <summary>" -- \
  env PR_TITLE="feat: add it" PR_BODY="$BODY" HEAD_REF=feat/bad-subject BASE_REF=main BASE_SHA="$BASE_SHA" HEAD_SHA="$BAD_SHA" \
  scripts/keel/repo/conventions.sh pr
write_product dev
expect_pass "a topic branch into the integration branch" -- pr "feat: add more" "$BODY" feat/topic dev
expect_refusal "a topic branch into the protected branch" "only dev may be merged into main" -- pr "feat: add more" "$BODY" feat/topic main
expect_pass "the integration branch into the protected branch" -- pr "chore: promote" "$BODY" dev main
expect_refusal "a pull request into a third branch" "pull requests go into dev, and dev into main, not next" -- \
  pr "feat: add more" "$BODY" feat/topic next

# The hooks.
git checkout --quiet -b dev
expect_refusal "a commit on the integration branch" "never commit to dev" -- scripts/keel/repo/hooks/pre-commit
git checkout --quiet main
expect_refusal "a commit on the protected branch" "never commit to main" -- scripts/keel/repo/hooks/pre-commit
git checkout --quiet feat/topic
expect_pass "a commit on a topic branch runs make check" "checked" -- scripts/keel/repo/hooks/pre-commit
printf 'fix: Add it\n' > "$WORK/msg"
expect_refusal "the commit-msg hook" "start the summary with a lowercase letter" -- scripts/keel/repo/hooks/commit-msg "$WORK/msg"
git checkout --quiet main
write_product

# The pre-commit hooks run `make check` without the git variables of the commit in progress. Here
# `make check` resolves a dependency as SwiftPM does in a fresh work tree: a clone under .build and
# its pin checked out by git of its own. With GIT_DIR inherited, as in a worktree, git can't read the
# pin; with GIT_INDEX_FILE inherited, as in `git commit -a` and `git commit <path>`, the checkout
# writes the dependency's tree into the index being committed. Each case commits through the hook
# and checks that the commit and the index hold what was committed. Keel's own pre-commit hook gets
# the same cases in a repository of its own.
DEPENDENCY="$WORK/dependency"
git init --quiet -b main "$DEPENDENCY"
(cd "$DEPENDENCY" && mkdir src && echo "dependency" > src/dependency.txt && commit "feat: the dependency")
export STANDIN_DEPENDENCY="$DEPENDENCY" STANDIN_PIN="$(git -C "$DEPENDENCY" rev-parse HEAD)"
git init --quiet -b topic "$WORK/elsewhere"
(cd "$WORK/elsewhere" && echo "elsewhere" > elsewhere.txt && commit "feat: elsewhere")

# stand_in_resolve: writes the stand-in for SwiftPM's resolve and ignores its .build.
stand_in_resolve() {
  mkdir -p scripts notes
  cat > scripts/resolve.sh <<'RESOLVE'
#!/usr/bin/env bash
# Stands in for a SwiftPM resolve: the dependency cloned under .build, its pin checked out by git.
set -euo pipefail
rm -rf .build
git clone --quiet --no-checkout "$STANDIN_DEPENDENCY" .build/dependency
git -C .build/dependency checkout --quiet --force --detach "$STANDIN_PIN"
echo "resolved"
RESOLVE
  chmod +x scripts/resolve.sh
  echo ".build/" > .gitignore
  echo "a" > notes/a.txt
  echo "b" > notes/b.txt
}
hook_commit() { git -c core.hooksPath="$HOOKS" commit --quiet --no-gpg-sign "$@"; }
# committed <name> <path> <status>: the commit holds <path> as the work tree does and none of the
# dependency's files, and `git status --porcelain` is <status> and reports no damaged index.
committed() {
  local name="$1" path="$2" expected="$3" status
  cases=$((cases + 1))
  [ "$(git show "HEAD:$path" 2>&1)" = "$(cat "$path")" ] || fail "$name: the commit doesn't hold $path as the work tree does"
  if git ls-tree -r --name-only HEAD | grep -q '^src/'; then fail "$name: the commit holds the dependency's files"; fi
  status="$(git status --porcelain 2>&1)"
  [ "$status" = "$expected" ] || fail "$name: the index is not what was committed:"$'\n'"$status"
}
# hook_cases <label>: commits through the hooks in $HOOKS on a topic branch of the current
# repository, then in a fresh worktree of it.
hook_cases() {
  local label="$1" top
  top="$(pwd)"
  echo "more" >> notes/a.txt
  expect_pass "$label: git commit -a" "resolved" -- hook_commit -a -m "fix: change a"
  committed "$label: git commit -a" notes/a.txt ""
  echo "again" >> notes/a.txt
  echo "c" > notes/c.txt
  git add notes/c.txt
  expect_pass "$label: git commit <path>" "resolved" -- hook_commit -m "fix: change a again" notes/a.txt
  committed "$label: git commit <path>" notes/a.txt "A  notes/c.txt"
  expect_pass "$label: git commit" "resolved" -- hook_commit -m "fix: add c"
  committed "$label: git commit" notes/c.txt ""
  git worktree add --quiet -b "fix/$label-worktree" "$WORK/$label-worktree"
  cd "$WORK/$label-worktree"
  [ ! -e .build ] || fail "$label: the worktree starts with a .build"
  echo "in a worktree" >> notes/b.txt
  git add notes/b.txt
  expect_pass "$label: a commit in a fresh worktree" "resolved" -- hook_commit -m "fix: change b"
  committed "$label: a commit in a fresh worktree" notes/b.txt ""
  cd "$top"
  git worktree remove --force "$WORK/$label-worktree"
  expect_refusal "$label: a commit whose repository git finds only through GIT_DIR" \
    "not $(cd "$WORK/elsewhere/.git" && pwd -P), the repository being committed" -- \
    env GIT_DIR="$WORK/elsewhere/.git" "$HOOKS/pre-commit"
}

git checkout --quiet -b fix/hook-env
stand_in_resolve
printf 'check:\n\t@scripts/resolve.sh\n\t@scripts/keel/repo/conventions.sh\n\t@echo checked\n' > Makefile
commit "chore: resolve a dependency in make check"
HOOKS=scripts/keel/repo/hooks
hook_cases vendored
echo "A $EMOJI_TEXT here" >> notes/a.txt
expect_refusal "vendored: git commit -a still checks the files" "remove the emoji" -- hook_commit -a -m "fix: change a"
reset_tree
rm -rf .build
git checkout --quiet main

OWN="$WORK/own-hook"
mkdir -p "$OWN/.githooks" "$OWN/tooling/lib"
cp "$SRC/.githooks/pre-commit" "$OWN/.githooks/pre-commit"
cp "$SRC/tooling/lib/hook-env.sh" "$OWN/tooling/lib/hook-env.sh"
cd "$OWN"
git init --quiet -b main
stand_in_resolve
printf 'check:\n\t@scripts/resolve.sh\n\t@echo checked\n' > Makefile
commit "chore: baseline"
git checkout --quiet -b fix/own-hook
HOOKS=.githooks
hook_cases own
unset STANDIN_DEPENDENCY STANDIN_PIN
cd "$APP"

# --- size.sh -----------------------------------------------------------------------------------
printf '# part\tsource\ttests\tsource patterns\ttest patterns\ncore\t3\t5\tmodules/core/**.swift ! **/Tests/**\tmodules/core/Tests/**\nguide\t10\t-\tdocs/guide.md\t-\n' > "$WORK/budgets.tsv"
expect_pass "sizes under budget" "$(printf '%-24s %14s %14s' core 2/3 2/5)" -- scripts/keel/repo/size.sh "$WORK/budgets.tsv"
printf 'let a = 1\nlet b = 2\n' >> modules/core/One.swift
expect_pass "a size over budget is reported" "$(printf '%-24s %14s %14s' core 4/3 2/5)  over budget" -- scripts/keel/repo/size.sh "$WORK/budgets.tsv"
expect_refusal "a size over budget fails with --strict" "core is over its budget" -- scripts/keel/repo/size.sh --strict "$WORK/budgets.tsv"
expect_pass "the growth since a ref" "+2 / +0" -- scripts/keel/repo/size.sh "$WORK/budgets.tsv" main
reset_tree

# --- gh.sh and merge-pr.sh ---------------------------------------------------------------------
export FAKE_ACCOUNT=example-owner FAKE_LOG="$WORK/gh.log"
expect_refusal "gh as another login" "the token acts as someone-else, not example-owner" -- \
  env FAKE_LOGIN=someone-else scripts/keel/repo/gh.sh pr list
export FAKE_LOGIN=example-owner
expect_pass "gh as the account" "gh: pr list" -- scripts/keel/repo/gh.sh pr list
git push --quiet origin main:refs/heads/fix/merged
pr_view() { printf 'OPEN\tfalse\t%s\t%s\t%s\tCLEAN\t%s' "$1" "$2" "$(git rev-parse main)" "${3:-}"; }
export FAKE_CHECKS=$'pass\tlinux'
: > "$FAKE_LOG"
expect_refusal "a merge without user.email" "git config --local user.email is unset" -- \
  env FAKE_PR="$(pr_view main fix/merged)" scripts/keel/repo/merge-pr.sh 7
cases=$((cases + 1))
[ ! -s "$FAKE_LOG" ] || fail "a merge without user.email refuses before asking GitHub anything"
printf '[user]\n\temail = global-only@example.invalid\n' > "$WORK/global-gitconfig"
expect_refusal "a merge with only a global user.email" "git config --local user.email is unset" -- \
  env GIT_CONFIG_GLOBAL="$WORK/global-gitconfig" FAKE_PR="$(pr_view main fix/merged)" scripts/keel/repo/merge-pr.sh 7
cases=$((cases + 1))
[ ! -s "$FAKE_LOG" ] || fail "a merge never takes a global user.email"
git config user.email merge-owner@example.invalid
expect_refusal "a merge into another branch" "targets dev, not main" -- env FAKE_PR="$(pr_view dev fix/merged)" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a gated merge without sign-off" "needs the owner's sign-off" -- \
  env FAKE_PR="$(pr_view main fix/merged needs-signoff)" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a merge with a failing check" "check 'linux' is fail" -- \
  env FAKE_PR="$(pr_view main fix/merged)" FAKE_CHECKS=$'fail\tlinux' scripts/keel/repo/merge-pr.sh 7
pr_raw() { printf '%s\t%s\tmain\tfix/merged\t%s\t%s\t' "$1" "$2" "$(git rev-parse main)" "$3"; }
expect_refusal "a closed pull request" "pull request #7 is CLOSED" -- env FAKE_PR="$(pr_raw CLOSED false CLEAN)" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a draft" "pull request #7 is a draft" -- env FAKE_PR="$(pr_raw OPEN true CLEAN)" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a pull request GitHub can't merge" "is not mergeable (DIRTY)" -- \
  env FAKE_PR="$(pr_raw OPEN false DIRTY)" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a pull request without checks" "pull request #7 has no checks" -- \
  env FAKE_PR="$(pr_view main fix/merged)" FAKE_CHECKS="" scripts/keel/repo/merge-pr.sh 7
expect_refusal "a pull request whose checks were all skipped" "no check of pull request #7 passed" -- \
  env FAKE_PR="$(pr_view main fix/merged)" FAKE_CHECKS=$'skipping\tlinux' scripts/keel/repo/merge-pr.sh 7
expect_pass "a merge deletes its topic branch" "deleted origin/fix/merged" -- env FAKE_PR="$(pr_view main fix/merged)" scripts/keel/repo/merge-pr.sh 7
cases=$((cases + 1))
grep -q "pr merge 7 --merge --match-head-commit $(git rev-parse main) --author-email merge-owner@example.invalid" "$FAKE_LOG" \
  || fail "the merge is a merge commit pinned to the checked head and authored with user.email"
write_product dev
git push --quiet origin main:refs/heads/dev
expect_refusal "a topic branch merged into the protected branch" "only dev goes there" -- \
  env FAKE_PR="$(pr_view main feat/topic)" scripts/keel/repo/merge-pr.sh 8
expect_refusal "the protected branch merged into the integration branch" "merges main into dev" -- \
  env FAKE_PR="$(pr_view dev main)" scripts/keel/repo/merge-pr.sh 8
expect_refusal "a merge into a third branch" "targets next, not dev or main" -- \
  env FAKE_PR="$(pr_view next feat/topic)" scripts/keel/repo/merge-pr.sh 8
expect_pass "a promotion keeps the integration branch" -- env FAKE_PR="$(pr_view main dev)" scripts/keel/repo/merge-pr.sh 8
cases=$((cases + 1))
git ls-remote --exit-code origin refs/heads/dev >/dev/null || fail "the integration branch stays after its promotion"
write_product

# --- Keel's own scripts/merge-pr.sh ------------------------------------------------------------
# The same merge without a product file; a stand-in for scripts/gh.sh hands every call to the fake gh.
SELF="$WORK/self"
git init --quiet --bare -b main "$WORK/self-origin.git"
mkdir -p "$SELF/scripts"
cp "$SRC/scripts/merge-pr.sh" "$SELF/scripts/merge-pr.sh"
printf '#!/usr/bin/env bash\nexec gh "$@"\n' > "$SELF/scripts/gh.sh"
chmod +x "$SELF/scripts/merge-pr.sh" "$SELF/scripts/gh.sh"
cd "$SELF"
git init --quiet -b main
git remote add origin "$WORK/self-origin.git"
commit "chore: scripts"
git push --quiet origin main main:refs/heads/fix/merged
: > "$FAKE_LOG"
expect_refusal "Keel's merge without user.email" "git config --local user.email is unset" -- \
  env FAKE_PR="$(pr_view main fix/merged)" scripts/merge-pr.sh 7
cases=$((cases + 1))
[ ! -s "$FAKE_LOG" ] || fail "Keel's merge without user.email refuses before asking GitHub anything"
expect_refusal "Keel's merge with only a global user.email" "git config --local user.email is unset" -- \
  env GIT_CONFIG_GLOBAL="$WORK/global-gitconfig" FAKE_PR="$(pr_view main fix/merged)" scripts/merge-pr.sh 7
cases=$((cases + 1))
[ ! -s "$FAKE_LOG" ] || fail "Keel's merge never takes a global user.email"
git config user.email keel-owner@example.invalid
expect_pass "Keel's merge deletes its topic branch" "deleted origin/fix/merged" -- \
  env FAKE_PR="$(pr_view main fix/merged)" scripts/merge-pr.sh 7
cases=$((cases + 1))
grep -q "pr merge 7 --merge --match-head-commit $(git rev-parse main) --author-email keel-owner@example.invalid" "$FAKE_LOG" \
  || fail "Keel's merge is a merge commit pinned to the checked head and authored with user.email"
cd "$APP"

# --- export.sh ---------------------------------------------------------------------------------
# A tree with every kind of content the export handles, and the tree it must write.
cat > PLAN.md <<'EOF'
# Plan

## 1. What it is

The plan cites AGENTS.md §1.

## 2. Private

Never published.
EOF
cat > AGENTS.md <<'EOF'
# Rules

## 1. Principles

Keep it plain; see PLAN.md §1.

## 2. Process

Private process.

## 3. Standards

Write tests.
<!-- public-mirror: begin private -->
A private line.
<!-- public-mirror: end private -->
EOF
cat > README.md <<'EOF'
# Example

See PLAN.md §1, `AGENTS.md` section 3 and [the rules](AGENTS.md#principles).
Upstream's PLAN.md and Upstream's own `AGENTS.md` stay as they are.
A [prototype](prototypes/one/notes.md) and [another](../prototypes/two.md) lose their links.
Quarantined: https://github.com/example-owner/example-dev/issues/12.
<!-- public-mirror: begin private -->
Private notes.
<!-- public-mirror: end private -->
EOF
printf '## 1.1.0 - 2026-02-01\n\nMore.\n\n## 1.0.0 - 2026-01-01\n\nFirst.\n' > CHANGELOG.md
printf '#!/usr/bin/env bash\necho run\n' > docs/run.sh && chmod +x docs/run.sh
printf 'not \xff UTF-8, PLAN.md stays\n' > docs/binary.dat
mkdir -p prototypes scripts/public public/docs && printf "# Notes\n" > prototypes/notes.md
printf 'exclude PLAN.md\nexclude AGENTS.md\nexclude **/LINK.md\nexclude prototypes/\nexclude history/\nexclude scripts/\nexclude public/\nexclude example.keel.json\nexclude Makefile\n\nderive ARCHITECTURE.md PLAN.md every 1\nderive ENGINEERING.md AGENTS.md cited 1 3\n' \
  > scripts/public/manifest
printf '# Architecture\n\nThe public plan.\n' > scripts/public/ARCHITECTURE.md.head
printf '# Engineering\n\nThe public rules.\n' > scripts/public/ENGINEERING.md.head
printf '# Example, in public\n' > public/CONTRIBUTING.md
mkdir -p public/docs && printf 'overlaid\n' > public/docs/guide.md
# Links to exported files, which the export writes as regular files holding what the exported tree
# holds at the target: through a chain, to an executable file, to a file the overlay replaces, and
# one the overlay supplies itself.
printf 'Shared; see PLAN.md \xc2\xa71.\n<!-- public-mirror: begin private -->\nA private shared line.\n<!-- public-mirror: end private -->\n' \
  > docs/shared.txt
printf '#!/usr/bin/env bash\necho tool\n' > docs/tool.sh && chmod +x docs/tool.sh
ln -s ../../docs/shared.txt modules/core/shared.txt
ln -s ../../modules/core/shared.txt spec/area/shared.txt
ln -s ../../docs/tool.sh modules/core/tool.sh
ln -s ../../docs/guide.md modules/core/guide.md
ln -s shared.txt docs/shared-public.txt && printf 'the public copy\n' > public/docs/shared-public.txt
commit "docs: add the public tree"

EXPECTED="$WORK/expected"
mkdir -p "$EXPECTED/docs" "$EXPECTED/modules/core/Tests" "$EXPECTED/spec/area/fixtures" "$EXPECTED/spec/decisions"
cat > "$EXPECTED/README.md" <<'EOF'
# Example

See ARCHITECTURE.md §1, `ENGINEERING.md` section 3 and [the rules](ENGINEERING.md#principles).
Upstream's PLAN.md and Upstream's own `AGENTS.md` stay as they are.
A prototype and another lose their links.
Quarantined: issue 12 of the development repository.
EOF
cat > "$EXPECTED/ARCHITECTURE.md" <<'EOF'
# Architecture

The public plan.

## 1. What it is

The plan cites ENGINEERING.md §1.
EOF
cat > "$EXPECTED/ENGINEERING.md" <<'EOF'
# Engineering

The public rules.

## 1. Principles

Keep it plain; see ARCHITECTURE.md §1.

## 3. Standards

Write tests.
EOF
printf '# Example, in public\n' > "$EXPECTED/CONTRIBUTING.md"
printf 'overlaid\n' > "$EXPECTED/docs/guide.md"
for f in CHANGELOG.md docs/run.sh docs/binary.dat docs/types.md docs/other.txt modules/core/RULES.md modules/core/One.swift \
  modules/core/Tests/OneTests.swift spec/area/README.md spec/area/fixtures/cases.json spec/decisions/README.md; do
  [ -e "$f" ] && cp -p "$f" "$EXPECTED/$f"
done
sed 's/PLAN\.md §2/ARCHITECTURE.md §2/' spec/decisions/0001-first.md > "$EXPECTED/spec/decisions/0001-first.md"
for f in docs/shared.txt modules/core/shared.txt spec/area/shared.txt; do printf 'Shared; see ARCHITECTURE.md \xc2\xa71.\n' > "$EXPECTED/$f"; done
for f in docs/tool.sh modules/core/tool.sh; do cp -p docs/tool.sh "$EXPECTED/$f"; done
printf 'overlaid\n' > "$EXPECTED/modules/core/guide.md"
printf 'the public copy\n' > "$EXPECTED/docs/shared-public.txt"

same_tree() {
  local out="$1"
  [ -z "$(find "$out" -type l)" ] || { echo "the tree holds a link" >&2; return 1; }
  diff -r "$EXPECTED" "$out" >&2 || return 1
  (cd "$EXPECTED" && find . -type f -perm -u+x | sort) > "$WORK/modes.expected"
  (cd "$out" && find . -type f -perm -u+x | sort) > "$WORK/modes.out"
  cmp -s "$WORK/modes.expected" "$WORK/modes.out" || { echo "executable files differ" >&2; return 1; }
}

cases=$((cases + 1))
scripts/keel/public/export.sh "$WORK/out" 2>/dev/null || fail "the export runs"
same_tree "$WORK/out" || fail "the export writes the expected tree"
cases=$((cases + 1))
echo "untracked" > docs/new.txt
rm docs/run.sh
scripts/keel/public/export.sh "$WORK/out-wt" 2>/dev/null || fail "the export of a working tree runs"
[ -f "$WORK/out-wt/docs/new.txt" ] && [ ! -e "$WORK/out-wt/docs/run.sh" ] \
  || fail "the export takes the files git would add and leaves out the deleted ones"
reset_tree
cases=$((cases + 1))
echo "later" > docs/later.txt
scripts/keel/public/export.sh --ref HEAD "$WORK/out-ref" 2>/dev/null || fail "the export of a commit runs"
same_tree "$WORK/out-ref" || fail "the export of a commit writes the commit's tree"
reset_tree

cases=$((cases + 1))
ln -s README.md ARCHITECTURE.md
scripts/keel/public/export.sh "$WORK/out-derived" 2>/dev/null || fail "the export of a link at a derived path runs"
cmp -s "$EXPECTED/ARCHITECTURE.md" "$WORK/out-derived/ARCHITECTURE.md" || fail "a derived document replaces a link at its path"
rm -rf "$WORK/out-derived"
reset_tree

expect_refusal "an export into a folder that is not empty" "is not empty" -- scripts/keel/public/export.sh "$WORK/out"
export_plant() {
  local name="$1" expected="$2"
  shift 2
  "$@"
  rm -rf "$WORK/out-plant"
  expect_refusal "$name" "$expected" -- scripts/keel/public/export.sh "$WORK/out-plant"
  reset_tree
}
export_plant "a private block inside another" "a private block opens inside another" \
  sh -c 'printf "public-mirror: begin private\npublic-mirror: begin private\n" >> docs/other.txt'
export_plant "a private block that never ends" "a private block never ends" \
  sh -c 'printf "public-mirror: begin private\n" >> docs/other.txt'
export_plant "a private block that ends without one open" "ends without one open" \
  sh -c 'printf "public-mirror: end private\n" >> docs/other.txt'
export_plant "a misspelled marker" "write \"public-mirror: begin private\"" \
  sh -c 'printf "public-mirror: start private\n" >> docs/other.txt'
export_plant "a manifest line it cannot read" "cannot read \"include docs/\"" \
  sh -c 'echo "include docs/" >> scripts/public/manifest'
export_plant "a derived section the source lacks" "PLAN.md has no section 9" \
  sh -c 'echo "derive EXTRA.md PLAN.md every 9" >> scripts/public/manifest'
export_plant "a link in the overlay" "holds a link" sh -c 'ln -s CONTRIBUTING.md public/LINKED.md'
echo outside > "$WORK/outside.txt"
export_plant "a link outside the repository" "docs/out.txt links to ../../outside.txt, outside the repository" \
  ln -s ../../outside.txt docs/out.txt
export_plant "an absolute link" "docs/abs.txt links to $APP/docs/other.txt, an absolute path" \
  ln -s "$APP/docs/other.txt" docs/abs.txt
export_plant "a link to an excluded file" "docs/plan.md links to PLAN.md, which the manifest excludes" ln -s ../PLAN.md docs/plan.md
export_plant "a link into an excluded folder" "links to prototypes/notes.md, which the manifest excludes" \
  ln -s ../prototypes/notes.md docs/notes.md
export_plant "a link through an excluded link" "docs/rules.md links to modules/core/LINK.md, which the manifest excludes" \
  ln -s ../modules/core/LINK.md docs/rules.md
export_plant "a link to nothing" "docs/gone.txt links to docs/missing.txt, which the source tree does not hold" \
  ln -s missing.txt docs/gone.txt
export_plant "a link whose target was deleted" "links to docs/shared.txt, which the source tree does not hold" rm docs/shared.txt
export_plant "a link to a folder" "docs/mods links to modules, a folder" ln -s ../modules docs/mods
export_plant "a loop of links" "a loop of links" sh -c 'ln -s b docs/a && ln -s a docs/b'
ln -s ../PLAN.md docs/plan.md && commit "docs: link the plan"
rm -rf "$WORK/out-plant"
expect_refusal "a link to an excluded file in a commit" "docs/plan.md links to PLAN.md, which the manifest excludes" -- \
  scripts/keel/public/export.sh --ref HEAD "$WORK/out-plant"
git reset --quiet --hard HEAD~1
export_plant "a product file without public keys" "no public keys" \
  sh -c 'perl -0pi -e "s/,\\s*\"public\".*\\}\\s*\\}\\s*\\z/\\n}\\n/s" example.keel.json'

# --- check.sh ----------------------------------------------------------------------------------
expect_pass "the exported tree may be published" "may be published" -- scripts/keel/public/check.sh "$WORK/out"
check_plant() {
  local name="$1" expected="$2"
  shift 2
  rm -rf "$WORK/tree" && cp -Rp "$WORK/out" "$WORK/tree"
  (cd "$WORK/tree" && "$@")
  expect_refusal "$name" "$expected" -- scripts/keel/public/check.sh "$WORK/tree"
}
check_pass() {
  local name="$1"
  shift
  rm -rf "$WORK/tree" && cp -Rp "$WORK/out" "$WORK/tree"
  (cd "$WORK/tree" && "$@")
  expect_pass "$name" "may be published" -- scripts/keel/public/check.sh "$WORK/tree"
}
check_plant "an excluded path" "PLAN.md: an excluded path" sh -c 'echo x > PLAN.md'
check_plant "a link in the tree" "a link; the public tree holds only files" ln -s README.md LINKED.md
check_plant "a marker left behind" "a private block marker the export left" sh -c 'echo "public-mirror: x" >> docs/other.txt'
check_plant "a mention of a left-out folder" 'names "prototypes/"' sh -c 'echo "see prototypes/a" >> docs/other.txt'
check_pass "a mention where it is allowed" sh -c 'echo "see prototypes/a" >> spec/area/README.md'
check_plant "a private word" 'names "EXAMPLE-DEV", a private address or name' sh -c 'echo "EXAMPLE-DEV" >> docs/other.txt'
check_plant "a plan identifier" 'the plan identifier "TASK-5"' sh -c 'echo "TASK-5" >> docs/other.txt'
check_pass "a plan identifier in a fixture" sh -c 'echo "{\"a\": \"TASK-5\"}" > spec/area/fixtures/more.json'
check_plant "an email address" 'the email address "someone@mail.example.co"' sh -c 'echo "someone@mail.example.co" >> docs/other.txt'
check_pass "allowed email addresses" sh -c 'echo "a@example.invalid b@example.net 1+x@users.noreply.github.com" >> docs/other.txt'
check_plant "a link to nothing" "links to gone.md, which the public tree does not hold" sh -c 'echo "[x](gone.md)" >> README.md'
check_plant "a citation of a left-out section" "cites ARCHITECTURE.md §2, a section the public ARCHITECTURE.md leaves out" \
  sh -c 'echo "See ARCHITECTURE.md §2." >> README.md'
check_plant "a citation of a missing subsection" "cites ENGINEERING.md §3.4, which ENGINEERING.md has no heading for" \
  sh -c 'printf "### 3.1 Tests\n" >> ENGINEERING.md && echo "See ENGINEERING.md §3.4." >> README.md'
check_plant "a change log out of order" "version 1.2.0 is not below the version above it, 1.0.0" \
  sh -c 'printf "\n## 1.2.0 - 2025-12-01\n" >> CHANGELOG.md'
check_plant "a change log heading out of shape" "a section heading that is not" sh -c 'printf "\n## Unreleased\n" >> CHANGELOG.md'
check_plant "a bare issue number in the change log" 'the bare "#4"' sh -c 'echo "Fixes #4." >> CHANGELOG.md'
check_plant "a missing change log" "CHANGELOG.md: missing" rm CHANGELOG.md
cases=$((cases + 1))
rm -rf "$WORK/tree" && cp -Rp "$WORK/out" "$WORK/tree" && echo key > "$WORK/tree/leaked.txt"
scripts/keel/public/check.sh "$WORK/tree" >/dev/null 2>&1 || fail "the secret scan runs only with --secrets"
expect_refusal "the secret scan" "gitleaks found secrets" -- scripts/keel/public/check.sh --secrets "$WORK/tree"
expect_pass "the secret scan of a clean tree" "may be published" -- scripts/keel/public/check.sh --secrets "$WORK/out"

# --- publish.sh --------------------------------------------------------------------------------
expect_refusal "publishing without a version" "give --version" -- scripts/keel/public/publish.sh
expect_refusal "publishing to the origin" "the remote is this repository's own origin" -- \
  scripts/keel/public/publish.sh --version 1.0.0 --remote "$WORK/origin.git"
perl -0pi -e 's/,\s*"author"[^}]*\}//' example.keel.json
expect_refusal "publishing without an author" "names no public.author" -- scripts/keel/public/publish.sh --version 1.0.0
write_product
expect_pass "a publish without --push commits in a clone" "nothing was pushed" -- scripts/keel/public/publish.sh --version 1.0.0
cases=$((cases + 1))
[ -z "$(git --git-dir="$MIRROR" for-each-ref)" ] || fail "a publish without --push leaves the mirror alone"
expect_pass "a publish" "pushed Example 1.0.0" -- scripts/keel/public/publish.sh --version 1.0.0 --push
cases=$((cases + 1))
[ "$(git --git-dir="$MIRROR" log -1 --format='%s|%an|%ae|%(trailers:key=Example-Release,valueonly)' main)" \
  = "Example 1.0.0|Example Owner|owner@example.invalid|1.0.0" ] || fail "the mirror commit names the version in its subject and trailer"
rm -rf "$WORK/published" && git clone --quiet "$MIRROR" "$WORK/published" && rm -rf "$WORK/published/.git"
diff -r "$WORK/out" "$WORK/published" >/dev/null || fail "the mirror holds the exported tree"
expect_refusal "a version the mirror holds" "the mirror already holds Example 1.0.0" -- scripts/keel/public/publish.sh --version 1.0.0 --push
expect_refusal "a tree identical to the last one" "identical to the last one published" -- scripts/keel/public/publish.sh --version 1.0.1 --push
echo "TASK-6" >> docs/other.txt && commit "docs: name a task"
expect_refusal "a tree the check refuses" "nothing was committed" -- scripts/keel/public/publish.sh --version 1.0.1 --push
git reset --quiet --hard HEAD~1
echo "more" >> docs/other.txt && commit "docs: add more"
expect_pass "a second publish" "pushed Example 1.1.0" -- scripts/keel/public/publish.sh --version 1.1.0 --push
rm -rf "$WORK/foreign" && git clone --quiet "$MIRROR" "$WORK/foreign"
(cd "$WORK/foreign" && echo x > x.txt && commit "chore: an edit by hand" && git push --quiet origin main)
echo "again" >> docs/other.txt && commit "docs: add again"
expect_refusal "a mirror with a commit the script did not make" "holds commits this script did not make" -- \
  scripts/keel/public/publish.sh --version 1.2.0 --push

if [ "$failures" -gt 0 ]; then
  echo "tooling-test: $failures of $cases cases failed" >&2
  exit 1
fi
echo "tooling-test: $cases cases passed"
