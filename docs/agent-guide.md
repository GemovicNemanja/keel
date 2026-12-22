# Agent guide

The playbook for working in Keel. [`AGENTS.md`](../AGENTS.md) is the rules: what's allowed, what's forbidden and what needs the owner's sign-off. This page is the how-to. Nothing here overrides the rules; where the two disagree, the rules win and this page gets fixed.

## Orientation ladder

Steps 1 to 3 are a one-time cost; steps 4 to 8 are paid again for each ticket.

| # | Read | The question it answers |
|---|---|---|
| 1 | `README.md` | What is Keel, and how does an app use it? |
| 2 | `AGENTS.md` | What am I allowed to do, and what needs sign-off? |
| 3 | `PLAN.md`, its overview and package list | Which packages exist or are planned, and on which platforms? |
| 4 | Your ticket's row in `PLAN.md`, and every section it cites | What exactly is in scope, and what must be merged first? |
| 5 | `spec/<area>/` for the behavior you touch | What contract, schema or corpus must the code satisfy? |
| 6 | The records in `spec/decisions/` that govern the area | Why was the obvious alternative rejected? |
| 7 | The package's `AGENTS.md` | What local rules, availability fallbacks and test patterns apply? |
| 8 | The package's tests | What does "working" mean here, concretely? |

Don't read a package's source top to bottom first: the spec and the tests give an accurate model, and tests are the part that can't lie.

## Working a ticket

1. **Confirm it's ready.** `git fetch origin`, then check that every ticket it depends on is merged into `origin/main`, and that a consumer change is ready to use what it adds. If not, stop and report.
2. **Get a worktree and a branch** from the fresh base, even when a harness made the worktree: `git worktree add --no-track -b <type>/<short-title> ~/keel-work/<short-title> origin/main`. Check that `git config user.email` there is the owner's personal address, and that the private product-name list exists (`AGENTS.md` non-negotiable 2): without it `make check` fails and prints how to create it.
3. **Scope it.** List the plan sections and specs it implements, the public symbols it adds or changes, and the gates it touches (`AGENTS.md` §7). Anything else is a follow-up.
4. **Contracts first.** When a spec or corpus doesn't answer a question, don't invent the behavior: propose the spec change as a gated pull request.
5. **Build it test first,** from the corpus cases or the invariant being protected, on a disposable home folder.
6. **Verify it** with the loop below, then **update what went stale** (`AGENTS.md` §8), `CHANGELOG.md` included.
7. **Commit** in cohesive Conventional Commits; the hooks check each subject. Check that every new commit's author is the owner's personal identity, then push the branch.
8. **Write the pull request body** from `.github/pull_request_template.md` to a file. The orchestrating session opens the pull request (`scripts/gh.sh pr create --base main --body-file <file>`), adds `needs-signoff` when a gate applies, and watches the checks (`scripts/gh.sh pr checks <n> --watch`).
9. **Fix every failure at its cause,** pushing to the same branch until the merge starts, never after.
10. **Merge, or hand off.** A gated pull request is reported and left open. Otherwise `scripts/merge-pr.sh <n>` merges it and deletes the branch. Then remove the worktree (`git worktree remove ~/keel-work/<short-title>`), delete the local branch and `git fetch --prune`.
11. **Report:** the branch or pull request, check results, gates touched, the consumer change that uses it (in generic words), open questions and follow-ups.

**Worker brief.** An orchestrating session starts a ticket agent with: the ticket ID and its `PLAN.md` row, the base (`origin/main` at a named commit), the consumer change it serves, the gates it touches, "read `AGENTS.md` and this guide first", the checks to run, and the report it expects back.
**Read-only agents** (research, review, QA) read committed state with `git show origin/main:<path>` and `git grep <pattern> origin/main`, never the main checkout's working tree, which may hold the owner's uncommitted edits.

## Navigation: I want to X

**Read first** is the minimum context that makes the change safe. **Changes together** must be consistent within one pull request.

| Goal | Read first | Changes together |
|---|---|---|
| Write or change a spec or corpus | The area's `README.md`, the `PLAN.md` sections it formalizes, related records | The contract, its schema and cases; `CHANGELOG.md` when an outcome changes; `needs-signoff` |
| Run a spike | Its `PLAN.md` row, `spec/decisions/` | `spikes/<slug>/` with a README that reproduces the evidence; a decision record; `PLAN.md` if a fallback is chosen; `needs-signoff` |
| Add a package | `PLAN.md`, `AGENTS.md` §3 to §5 | `Package.swift` with the target's `exclude` of its rule files; its `AGENTS.md` and `CLAUDE.md` symlink (template below); its row in `scripts/budgets.tsv`; its test target and first tests; `AGENTS.md` §3; `README.md`'s table; `CHANGELOG.md`; a decision record; `needs-signoff` |
| Add or change public API | The package's `AGENTS.md`, `CHANGELOG.md` | Source, tests, `///` comments, the changelog entry with migration notes for a break, the `diagnose-api-breaking-changes` output in the pull request; `needs-signoff` |
| Use a macOS 26 API | `AGENTS.md` §5, the package's `AGENTS.md` | The availability-guarded path, the macOS 15 fallback, a test of the fallback, the package's list of such pieces |
| Change the design configuration | `spec/design/`, `AGENTS.md` §4 | The schema, the default file, its layering cases, the design package's reader; `needs-signoff` |
| Touch the updater or release scripts | `PLAN.md`, the distribution records in `spec/decisions/` | Code plus negative tests (a bad signature, a wrong hash, a tampered bundle); an independent review; `needs-signoff` |
| Change the vendored tooling | `tooling/README.md`, `spec/update/README.md`, `spec/state-register/README.md` | The script, its cases in `scripts/tooling-test.sh`, `tooling/README.md`; for a product-file or state-register key, the schema, its samples and the reader in `tooling/lib/KeelTooling.pm` (`needs-signoff`); for a shared rule text, `needs-signoff`; `CHANGELOG.md` |
| Edit a file another tool owns | `AGENTS.md` §4.6, §12 | Backup, atomic write and parse check, with tests on a disposable home; an independent review |
| Change CI, hooks or `make` targets | `AGENTS.md` §10, `.github/workflows/`, `Makefile` | The change; `AGENTS.md` §10; this guide's loop; the pull request template |
| Change a rule | `AGENTS.md` §8 | `AGENTS.md`; this guide if a procedure changed; `needs-signoff` for the non-negotiables, §4, §7, a cap or the product-name check |
| Record a decision | `spec/decisions/` | The record and its index row in `spec/decisions/README.md`; any plan or spec change it requires; `needs-signoff` |

## The verification loop

Run these before every push, cheapest first.

| Step | Command | What it catches |
|---|---|---|
| 1 | `make check` | Everything Linux CI runs: the conventions below, formatting, warnings, failing tests, and a public API break since the last release tag that `CHANGELOG.md` doesn't announce |
| 2 | `scripts/conventions.sh subject "<title>"` and `scripts/conventions.sh branch "$(git branch --show-current)"` | A pull request title or branch name that breaks `AGENTS.md` §9 |
| 3 | `make test` on a Mac, when the change touches a package marked Darwin, and `make test-macos` when that package has a `MacOS…` suite; `make snapshots`, reading each image, when a design primitive or component looks different | Darwin-only code that Linux CI compiles out, behavior only a real macOS service shows, and a look that tests on values miss |
| 4 | `swift package diagnose-api-breaking-changes origin/main`, on a Mac, when public API changed | A break the changelog and the version don't account for |
| 5 | A consumer built against the change through `swift package edit`, never committed | A package that passes its own tests but doesn't fit the app it is for |
| 6 | `make size DIFF=origin/main`, when Swift sources changed, pasted into the Size section | A product past its budget in `scripts/budgets.tsv`, and the growth the pull request adds |

`make conventions` checks: `CLAUDE.md` symlinks beside every `AGENTS.md`; an `AGENTS.md` and a test target for every package, and a `README.md` in every spec area; `LICENSE`, `NOTICE` and `CHANGELOG.md`; caps on `AGENTS.md`, this guide, package rules, `PLAN.md` and decision records, and line lengths;
the macOS floor in `Package.swift`; a `scripts/budgets.tsv` row for each product of `PLAN.md` §2.1 and nothing else; emoji; Keel ticket IDs outside `PLAN.md` and consumer ticket, spike and decision IDs anywhere; absolute home paths, and home paths in test sources; a test file that sets `com.apple.quarantine` and names a `.app` bundle;
product names from the private list in every file (binary ones too), path, symlink target, commit message, branch and pull request, and a file named like that list anywhere (a missing list fails on a Mac and, with `CI` set, is skipped with a note);
the words of every vendored list in `scripts/domain-words/` in code and contracts (every text file under `Sources/`, `Tests/`, `tooling/` and `spec/`, and `Package.swift`; in Markdown only table rows); single-home facts;
relative Markdown links; the decision index; fixture manifests named in their README; schema samples (`spec/conventions/README.md`): each schema-sample manifest in `spec/` validated against the schema it names, and every schema in `spec/conventions/` with a valid and an invalid sample; each data file in `spec/` outside `fixtures/` whose first member is a relative `$schema` validated against it;
case-only path conflicts, conflict markers, files over 512 KB, invalid JSON, carriage returns and trailing whitespace; `fatalError` and `preconditionFailure` outside tests, and unsafe code, tests included, without a `// SAFETY:` comment directly above that states the invariant.

Evidence rules: a zero exit code proves nothing; tests assert outcomes (the bytes on disk, the parsed values, the messages on the wire). The test plan lists the commands you ran and what you observed, with the macOS version for Darwin-only behavior.

## Definition of done

1. The ticket's "Done when" is demonstrably true, and the pull request shows the evidence.
2. The code follows `AGENTS.md` and the package's `AGENTS.md`, read before starting and again before opening the pull request.
3. Every new code path has tests, macOS 15 fallbacks included.
4. Behavior matches the merged specs; any contract change went through a gated pull request.
5. Every public change has its `///` comment and its `CHANGELOG.md` entry; a break has migration notes and is marked for a breaking version.
6. Rule files the change made stale are updated in the same pull request.
7. Branch, commits and title follow `AGENTS.md` §9 in time-stable language.
8. `make check` passes locally and every CI check is green.
9. The pull request body is complete: Summary, Why with the plan ticket, Test plan, Public API, Size, Consumer, and Changed expectations and Sign-off where they apply.
10. It is merged with a merge commit and its branch and worktree removed, or, when gated, reported and left open.

## Anti-patterns

Each has a tempting local justification and a bad global outcome.

- **Don't name a product, or branch on one,** even in a test, an example, a commit message or a pull request: a parameter with a tested default serves every app. Describe a consumer generically, and keep its ticket IDs out.
- **Don't add a package, symbol or key a consumer doesn't use yet.** Unused public API still has to be kept compatible.
- **Don't break a public symbol in a non-breaking release,** even one you believe nobody calls.
- **Don't touch a real home folder or a real host configuration** "just to check": inject a disposable one.
- **Don't write a design value in Swift.** It belongs in the configuration file, where an app can override it.
- **Don't raise the macOS floor for one API.** Guard it and write the fallback.
- **Don't invent behavior a spec doesn't define.** A guessed error code, default or limit becomes a contract every consumer inherits.
- **Don't say the same thing twice.** A copy in prose, a second fixture or a captured file drifts from the original.
- **Don't weaken a check or merge on red or pending; don't squash, rebase-merge or rewrite pushed history, or edit a merged decision record.**
- **Don't let parallel work collide:** one worktree per agent, no commits to another agent's branch, no ticket before its dependencies merge.
- **Don't reach outside the repository** without asking: caches, other repositories, keychain items, system settings, the global `gh` account.

## Conventions that fail quietly

Mistakes no check catches. A review that finds a new one adds it here (`AGENTS.md` §8).

- Reading the clock, the time zone, the locale or the home folder inside logic instead of taking them as inputs: tests still pass on one Mac.
- A Darwin-only import in a package marked Linux, outside `#if canImport(Darwin)`: macOS builds pass and only Linux CI notices.
- A fallback that compiles but is never run because every test Mac is on macOS 26.
- A default that suits the first consumer and silently decides for the next one.
- Swift or Swift Testing features newer than `Package.swift`'s tools version, such as a `try` inside an `#expect` comparison or `#expect(throws:)` returning the error: the Mac's newer toolchain accepts them and an older one fails. When tests change, also run `swift test` with a Swift 6.0 toolchain, such as the `swift:6.0` Linux container.

## CI minutes

Keel's repository is public, so GitHub's standard runners cost no minutes. The `macos` job still runs only on tags and by hand, which keeps pull requests fast; run Darwin tests locally (`AGENTS.md` §10).

## Package rules template

Every package under `Sources/` has an `AGENTS.md` with a `CLAUDE.md` symlink beside it (`ln -s AGENTS.md CLAUDE.md`). Keep it specific and within its cap; cross-cutting rules stay in `AGENTS.md`.

```markdown
# Agent rules — <Package>

One paragraph: what this package does in generic terms, and the PLAN.md sections and specs it implements.

## Purpose
## Boundaries
- **Platforms:** Linux and Darwin, or Darwin only. **Depends on:** … **Must not depend on:** … **Sign-off gates:** …
## Public API
## Availability
- Every API newer than macOS 15 it uses, and its fallback.
## Test expectations
- Where tests live, which corpora they load, which invariants they protect.
## Gotchas
## When to update this file
```

## When the rules and the code disagree

1. Merged, working code wins over a rule document that describes something else: fix the document. In-flight work loses to the rule: fix the code. `PLAN.md` and `spec/` never lose automatically: fix the code, or propose a gated contract change.
2. Fix it in the same pull request, in the right file: cross-cutting conventions in `AGENTS.md`, package rules in the package's `AGENTS.md`, procedures here.
3. A pattern in the code that no rule names is also drift: propose the rule. Silently ignoring a stale rule is the worst outcome available.

If you find a security or privacy problem (a secret or real data in the diff, a verification that can be bypassed), tell the owner in the session before writing it into a commit, issue or pull request: this repository is public.
