# AGENTS.md — rules for working on Keel

This file is the single source of truth for how every contributor, human or agent (Claude Code, Codex, Cursor), works in this repository. `CLAUDE.md` is a symlink to it, so every tool reads the same rules. Edit only `AGENTS.md`.

What to build is defined by `PLAN.md` and the contracts under `spec/`. This file defines how. The step-by-step playbook is [`docs/agent-guide.md`](docs/agent-guide.md).

**Non-negotiables**, in priority order:
1. **Never break a consumer without a breaking version and migration notes.** A change that removes or changes a public symbol, a published schema, a corpus outcome or documented behavior takes a breaking version (the minor while Keel is 0.x, the major from 1.0; §9) and a `CHANGELOG.md` entry that tells a consumer what to change (§9). A data file a consumer already has keeps reading.
2. **Nothing product-specific, and no consumer named.** No consumer's name, ticket, spike or decision ID, folder, wording or special case appears in the repository, its commits or its pull requests. A consumer is "the first consumer app" or "a consumer with a Rust core"; what one app needs becomes a parameter, a hook or a configuration value.
   `make conventions` refuses consumer ID forms and product names everywhere, and the words of `scripts/domain-words/*.txt` in code and contracts (§4). Product names come from a private list, never the repository, not even hashed: the file `KEEL_PRODUCT_NAMES_FILE` names, by default `~/.config/keel/product-names` (a lowercase name per line, `#` comments); in CI the `KEEL_PRODUCT_NAMES` secret.
   Without the list, `make check` fails on a Mac and says how to create it; in CI (`CI` set), as for a pull request from a fork, the check is skipped, says so in its output and the job summary, and passes, and the maintainer's CI run covers it. Refusals give a position and mask the name.
3. **Never touch real data.** Tests, samples and examples use a disposable home folder under the temporary directory. Never read, write, move or delete a real agent-host configuration, a consumer app's data folder, the keychain or the person's home folder contents (§12).
4. **Never commit directly to `main`.** Every change goes through a topic branch and a pull request (§9).
5. **Never merge a gated pull request without the owner's explicit sign-off** (§7). Every change to the public API is gated.
6. **Never weaken a test, fixture expectation, lint or threshold to get green, and never merge while a check is failing or pending** (§6, §10).
7. **Never `--no-verify`, never rewrite pushed history, never squash, and never push to a branch once its merge has started** (§9).
8. **Every package has tests, and every new code path gets tests in the same pull request** (§6).
9. **Build only what a consumer uses.** No package, public symbol, parameter or configuration key without a consumer change ready to use it, and nothing "for later" (§2).
10. **macOS 15 is the floor.** Every package builds for macOS 15. An API from a later macOS is used only behind `@available` or `#available` with a fallback that works on macOS 15, and the fallback is tested. Packages marked Linux build and test on Linux (§5).
11. **The repository is public.** Everything pushed is published at once: no secrets, signing material, real data, private plans or unreleased product details (§9).
12. **Update the rules your change makes stale in the same pull request** (§8). **Verify every symbol you write** against the installed SDK; keep ticket IDs and emoji out of code, specs, docs, branch names and commit messages (§5).

## 1. Authority and precedence

| Source | Owns |
|---|---|
| `PLAN.md` | What to build and why: the packages, their platforms, their order and the tickets. |
| `spec/<area>/` | Versioned contracts, schemas and conformance corpora. Code implements them. |
| `spec/decisions/` | Decision records, spike results included. Immutable once merged. |
| `AGENTS.md` | How work is done: process, conventions, sign-off gates. |
| `Sources/<Package>/AGENTS.md` | One package's rules. Must not contradict this file. |
| `docs/agent-guide.md` | The playbook. Where it disagrees with this file, this file wins and the guide gets fixed. |
| `CHANGELOG.md` | Every change a consumer sees, by version, with migration notes for each breaking change. |

- When two documents disagree, the higher row wins, and code comments rank below all of them. A contradiction is a defect: fix it in the same pull request instead of silently picking a side. When a document disagrees with code, §8 decides.
- A decision record that changes planned or specified behavior updates `PLAN.md` or the spec in the same pull request.

## 2. North star and non-goals

**Goal.** Keel is the shared foundation for Mac apps: Swift packages for the parts every such app needs (an MCP server, a strict YAML reader, atomic file writes, file watching, settings, agent-host configuration, an updater, a data-driven design system, test support) and the repository tooling that builds, checks and releases them.
Any app adopts it by depending on its packages at an exact version (`README.md`).

**Non-goals.**
- Product logic of any kind. A behavior only one app wants stays in that app; Keel offers the hook it plugs into.
- Scaffolding or extension points "for later", packages without a consumer, or a language other than Swift until a consumer in it exists.
- Telemetry, analytics, licence checks, model calls or network access, except in a package whose purpose is a network operation the consuming app calls (the updater).

## 3. Repository map

| Path | What lives there |
|---|---|
| `PLAN.md` | The plan. Plan changes need sign-off (§7). |
| `AGENTS.md`, `CLAUDE.md`, `docs/agent-guide.md` | These rules (`CLAUDE.md` is a symlink); the playbook, with the package rules template. |
| `README.md`, `CHANGELOG.md` | What Keel is and how an app adopts it; the consumer-facing change log. |
| `LICENSE`, `NOTICE`, `THIRD_PARTY_NOTICES.md` | The Apache License 2.0, the attribution notice that ships with it, and the licences of bundled third-party files (fonts, icons). |
| `spec/<area>/`, `spec/decisions/` | Contracts, schemas, corpora and decision records; `spec/design/` holds the design configuration format and its default file. |
| `Package.swift`, `Sources/<Package>/`, `Tests/` | The Swift packages, each with its own `AGENTS.md`, and one test target per package. |
| `spikes/<slug>/` | Throwaway spike prototypes, never built by `make check`. |
| `tooling/` | What consumers vendor at a pinned tag: repository, public-mirror, release and update scripts, and the shared rule texts under `tooling/repo/rules/`. |
| `Makefile`, `scripts/` | Every command (`make help`); the checks behind them, the schema checker `schema-check.pl`, the vendored domain-word lists, the size budgets (`budgets.tsv`), `gh.sh` and `merge-pr.sh`. The product-name list is never here (non-negotiable 2). |
| `.githooks/`, `.github/`, `.cursor/`, `.claude/` | Hooks `make setup` installs; CI, the pull request template, Dependabot; Cursor's pointer here; Claude Code settings that only deny. |

The map includes paths that tickets create. A pull request that adds or renames a top-level path or a package updates it.

## 4. Architecture principles

These hold everywhere. Code that violates them is wrong by default; an exception needs a decision record and sign-off.
1. **Generic building blocks.** A package names what it does, never who uses it. A second consumer's need becomes a parameter, a protocol or a hook with a tested default, not a branch on who is calling.
2. **Everything outside is injected.** Logic takes the clock, the time zone, the locale, the home folder, file-system roots and the process environment as inputs. Only a package's thin edge touches `FileManager`, `Date()`, `ProcessInfo` or the network, so tests run against values and disposable folders.
3. **Data-driven design.** The design system's look is one configuration file in a published JSON format (`spec/design/`). Keel ships one default file; an app may register its own file in the same format, whose values override the default key by key while every value it leaves out still comes from the default. No colour, size, radius or material value is written in Swift.
4. **Plain data at the seams.** Schemas, corpora and the design configuration are plain files with published schemas, so a consumer in another language can read them and run the same corpora.
5. **Platform code at the edges.** Packages marked Linux import Foundation and nothing Darwin-only. AppKit, SwiftUI, FSEvents, `SMAppService` and other Apple frameworks live only in packages marked Darwin, which sit behind `#if canImport(Darwin)` so the package resolves on Linux.
6. **Edits to files Keel does not own are careful.** Code that changes a file a person or another tool owns (an agent host's configuration) keeps a backup, writes atomically, checks the result still parses, and leaves everything it does not own untouched.
7. **Dependencies are the consumer's cost.** Each dependency reaches every app that adopts Keel, so a new one needs a decision record (§7), and one that brings native code, network access or a build plugin says so in its Why.
8. **Contracts before code.** When a spec or corpus is missing, ambiguous or wrong, stop and propose the spec change (§7) instead of coding around it.

## 5. Coding standards

- **Toolchain.** Swift 6 language mode with strict concurrency. `Package.swift` declares `.macOS(.v15)` and nothing higher; `make conventions` refuses another macOS floor. `swift format` is authoritative (`make fmt`); `make fmt-check` runs `swift format lint --strict`. Every target builds with warnings as errors (`make lint`).
- **Availability.** A macOS 26 API is wrapped in `if #available(macOS 26, *)` or a declaration marked `@available(macOS 26, *)`, with a macOS 15 path beside it that a test covers. The package's `AGENTS.md` lists every such piece and its fallback.
- **Packages.** Sources in `Sources/<Package>/`, tests in `Tests/<Package>Tests/`, names prefixed `Keel`. Each target in `Package.swift` excludes its `AGENTS.md` and `CLAUDE.md`. A new package needs a decision record and a `PLAN.md` row.
- **Public API.** Every public declaration has a `///` comment that says what it does and what it throws; the root `.swift-format` requires it. Keep the public surface minimal: `package` or `internal` unless a consumer calls it.
- **Errors.** Library code throws typed errors. No force unwrap, `try!`, implicitly unwrapped optional, `fatalError` or `preconditionFailure` on any path reachable from files, input, settings or the OS.
  The root `.swift-format` enforces the first three, `Tests/.swift-format` allows them in tests, and `make conventions` refuses the last two outside tests. A `// swift-format-ignore: <Rule>` names the rule and the reason on the same line.
- **Unsafe code.** `@unchecked Sendable`, `nonisolated(unsafe)`, `unowned(unsafe)`, unsafe pointers and `unsafeBitCast` each carry a `// SAFETY:` comment directly above stating the invariant, tests included, and the pull request gets an independent review (§7). `make conventions` checks the comment.
- **Version.** Keel's version is its tag. No source file holds a version literal; `CHANGELOG.md` names each version's changes.
- **Strings.** Keel's packages hold no sentences a person reads, except messages a registry in `spec/` defines; an app supplies its own wording through parameters.
- **Comments** explain why, never what, and never mention tickets, milestones, pull requests, the plan or a product. **No emoji** anywhere in the repository or in commit messages.
- **Time-stable language** everywhere but `PLAN.md`: no ticket or spike IDs, "for now", "coming soon" or "not yet". A Keel ticket ID belongs only in the pull request's `Plan ticket:` line. A consumer's ticket, spike or decision ID belongs nowhere here; its mapping to Keel tickets lives in the consumer's own plan.
- **Say it once.** A shape is declared once, in a schema or a type generated from it; documents link to it, never restate it. Facts with one home are listed in `scripts/single-home.tsv`, which `make conventions` enforces.
- **Verify every symbol.** Any type, function, flag, error code or path written into a spec, doc, message or example must exist; grep before writing it. Apple and SwiftPM APIs are checked against the installed SDK's interfaces. Describe what exists; if something is absent, say so plainly.

## 6. Testing discipline

- **Every package has a test target, and every new code path gets tests in the same pull request**, written with Swift Testing (`import Testing`). `make conventions` refuses a package without `Tests/<Package>Tests/`.
- **Offline, deterministic and fast.** No network, no wall clock, no real home folder, no sleeps. Time comes from an injected clock and named time zones. Tests write only under a unique folder in the temporary directory; `make conventions` refuses a home path in test sources.
- **Corpora and fixtures are the source of truth**, loaded from `spec/` at run time, never copied into tests. An empty or missing manifest fails. A corpus outcome is a contract every consumer's tests rely on: changing one is a Public API change.
- **Both floors are proven.** A package with a macOS 26 path tests its macOS 15 fallback by injecting the availability decision, so the fallback runs on any Mac.
- **Never weaken a check.** A red check is information; fix the cause. A flaky test is fixed, or quarantined with `.disabled("quarantined: <issue link>")`, never retried until it passes.
- **Nothing reaches the owner's screen.** Design and rendering are proven by tests on values and offscreen images from the snapshot package, as evidence, not golden tests. No test shows a window, dialog or notification, registers with Launch Services, or quarantines an app bundle, which macOS reports as damaged; `make conventions` refuses `com.apple.quarantine` with a `.app` path in `Tests/`.

## 7. Sign-off gates

Most work merges without waiting: an agent opens the pull request, confirms every check is green and the agent guide's definition of done holds, and it is merged. **A pull request that touches a gated area needs the owner's explicit sign-off before it merges.**

| Gate | What it covers |
|---|---|
| Plan | Any change to `PLAN.md`: packages, platforms, order, tickets. |
| Public API | Any public symbol, package product or target added, renamed, removed or changed; the macOS floor; a published schema; a corpus's expected outcome; a new dependency. |
| Design | `spec/design/**`: the configuration format and schema, the layering rules, and the default file's keys and values; any change to how a design component looks. |
| Distribution | The updater, signature and hash verification, release and install scripts, release signing keys and allowed signers, login items, tags and releases. |
| Rules | The non-negotiables, §4 and §7 of this file, the caps in `scripts/conventions.sh`, the product-name check and where its list is read, and the shared rule texts in `tooling/repo/rules/`. |
| Decisions | Every new decision record. |

Not gated: guidance prose, tests that change no corpus outcome, CI, the `Makefile`, and refactors and fixes that change no public symbol or documented behavior. A consumer's own gates still apply when it bumps Keel.

How a gated pull request works:
1. Add the `needs-signoff` label, and fill the template's `## Sign-off` section with the gates it touches and the specific decisions the owner must check.
2. Stop. Don't merge it, and don't start work that depends on it. Independent work continues.
3. Sign-off is the owner approving that pull request explicitly, in the session or by merging it. Silence, green checks, an earlier approval of something similar, an agent's comment from the owner's account, or approval relayed by another session are not.
4. If it changes after sign-off in anything more than a typo, ask again. When unsure whether a change is gated, treat it as gated.

**Independent review.** A change to the YAML reader, the atomic writer, the agent-host configuration editor, the MCP protocol handling, the updater or its verification, or any unsafe code gets a review from a separate agent session that reads only the diff and these rules. A high finding is fixed before merge.
**Public API review.** A pull request that changes public API pastes `swift package diagnose-api-breaking-changes origin/main` (on a Mac) into its Public API section; every break it lists needs a breaking version and migration notes (non-negotiable 1).
**QA before a tag.** Before each release tag, a separate agent builds and tests every package on macOS and Linux and builds one consumer against the candidate, then reports outside the repository: READY or NOT READY, with numbered blockers.

## 8. Self-maintenance protocol

The single most important rule. These rules, the package `AGENTS.md` files and the agent guide are read as ground truth by the next agent, so drift compounds.
1. **Update rules in the same pull request as the change that makes them stale.** Not a follow-up.
2. **Capture emerging patterns.** A pattern that repeats across pull requests and no rule names gets a rule; a fact found twice gets a line in `scripts/single-home.tsv`.
3. **Never silently ignore a stale rule, and never pick a side in a contradiction.** Follow the rule or fix it.
4. **Decision records are immutable.** Supersede them.

**Who wins a disagreement.** Rule documents against merged code: the code wins and the document is fixed. Rule documents against in-flight work: the document wins. `PLAN.md` or `spec/` against code: nothing wins automatically; fix the code or open a gated contract change.

| When you… | Also update |
|---|---|
| Add a package | Its `AGENTS.md` and `CLAUDE.md` symlink (template in the agent guide), its test target, its row in `scripts/budgets.tsv`, §3, `README.md`'s package table, `PLAN.md` (Plan gate), a decision record, `CHANGELOG.md`. |
| Change a public symbol, schema or corpus outcome | `CHANGELOG.md` with migration notes for a break, the package's `AGENTS.md`, and the Public API section of the pull request. |
| Add or rename a top-level path | §3, and the domain-word scope in `scripts/conventions.sh` when it holds code or contracts. |
| Change the check loop: `make` targets, hooks, CI jobs | §10, the guide's verification loop, the pull request template. |
| Learn of a new consuming product | Tell the owner, who adds it to the private list and the `KEEL_PRODUCT_NAMES` secret. Never write it, or a hash of it, into the repository. Vendor its domain-word list, if it keeps one, into `scripts/domain-words/`, named by its role; copy every later change to a vendored list. |

**Agent memory hygiene.** When a saved memory contradicts the current rules or code, update or delete it. Don't save to memory what the repository records.

## 9. Commits, pull requests, merging and releases

Every commit subject follows `<type>(<optional-scope>): <imperative summary>`: one line, imperative, under 70 characters, starting lowercase, no trailing period. Identifiers keep their own case. On a `dependabot/*` branch, Dependabot's own `ci: Bump <action> from <version> to <version>` keeps its capital, which no setting removes.

| Type | Use when | Example |
|---|---|---|
| `feat` | a capability is added | `feat(yaml): report the byte span of each scalar` |
| `fix` | a bug in existing behavior is corrected | `fix(files): sync the folder after the rename` |
| `docs` | documentation, specs, corpora or decision records only | `docs(design): specify the override layering` |
| `style` | formatting only | `style: apply swift format` |
| `refactor` | neither fixes a bug nor adds a capability | `refactor(mcp): split the handshake from dispatch` |
| `perf` | a measured performance improvement | `perf(watch): coalesce events per folder` |
| `test` | tests only | `test(hosts): cover a configuration without a servers key` |
| `build` | the package, dependencies, signing or release scripts | `build: pin the swift-argument-parser version` |
| `ci` | CI workflows | `ci: run the macos job on release tags` |
| `chore` | housekeeping and spike prototypes | `chore(spikes): prototype the glass fallback` |
| `revert` | undoing a commit; the body names the original | `revert: feat(yaml): accept flow mappings` |

- **Scope** is a package without its prefix, lowercased (`yaml`, `mcp`, `files`, `design`), a spec area, `spikes` or `rules`. Omit it for repository-wide changes. The body explains why; trailers go last; a breaking public change uses `!` and a `BREAKING CHANGE:` trailer.
- **Hygiene.** One cohesive unit per commit. Never `--no-verify`: if a hook is wrong, fix the hook. Never force-push, rebase or amend anything pushed. To pick up newer work, merge `origin/main` into your branch. Never commit secrets, signing material, real data or build output.
- **Pull requests.** The title follows the subject format. The body comes from `.github/pull_request_template.md`: Summary (the end state), Why with `Plan ticket:`, Test plan (commands run and what you saw; "CI is green" is not a test plan), Public API, Size, Consumer (described generically, never named), Changed expectations and Sign-off when they apply.
  One ticket, one pull request, with its tests and rule updates. A ticket too large for one reviewable pull request is split before work starts.
- **Branches.** `main` is the only persistent branch. Topic branches are named `<type>/<short-title>`, lowercase and hyphenated, created from a freshly fetched `origin/main`.
- **Merging.** `scripts/merge-pr.sh <number>` merges with a merge commit, authored with this repository's `git config --local user.email` (§12), only when every check passed and the branch is clean, then deletes the topic branch once `origin/main` holds all of it. Never squash or rebase-merge. Once a merge has started, never push to that branch again.
- **Every check is required,** whether or not branch protection is configured; `scripts/merge-pr.sh` enforces it. The pre-commit hook refuses a commit on `main`, except the repository's first commit, which the owner or an agent the owner asks makes on `main`.
- **Releases** are annotated tags `v<major>.<minor>.<patch>` on `main`, signed with the owner's existing SSH signing key (Keel has no key of its own), made by the owner only after QA (§7); consumers pin those tags. Each tag has its `CHANGELOG.md` section, and every breaking change in it carries migration notes.
  **Versioning.** Keel is 0.x while its API settles: a breaking change bumps the minor, a capability or a fix the patch. 1.0 comes once both founding consumer apps ship on Keel, the first in its own 1.0; from then on a break bumps the major, a capability the minor, a fix the patch.
- **Consumers** depend with `.package(url:exact:)` and commit `Package.resolved`, so every bump is a reviewed pull request in the consumer. A committed consumer manifest never points at a branch or a local path.

## 10. CI and the local check loop

- **Once per clone**, run `make setup`: it points git at `.githooks`, which worktrees share. `pre-commit` refuses a commit on `main`, then runs `make check` as it runs by hand, without git's variables for the commit in progress (`tooling/lib/hook-env.sh`); `commit-msg` runs `scripts/conventions.sh subject`.
- **Before every push**, run `make check`. It runs everything Linux CI runs. The hook runs it too, so keep it fast; split a slow step rather than skip it.
- **Darwin-only code.** When a change touches a package marked Darwin, also run `make test` on a Mac, since Linux CI compiles it out, and `make test-macos` when the package has a `MacOS…` suite (`KEEL_MACOS_TESTS=1`; real FSEvents streams and the like, never a window); when it changes how a design primitive or component looks, also run `make snapshots` and look at each image.

`make check` runs, cheapest first: `make conventions` (`scripts/conventions.sh`, listed in the agent guide; it needs the private product-name list), `make fmt-check`, `make lint`, `make test`, which runs the Swift tests and every `scripts/*-test.sh` (the conventions, the schema checker, `tooling/`), and `make api-break` (an API break since the last tag needs a Breaking entry in `CHANGELOG.md`).
The Swift steps say so and pass while the repository has no `Package.swift`. Outside `make check`: `make build`, `make fmt`, `make test-macos`, `make size`, which measures each product against `scripts/budgets.tsv` and fails over budget, and `make snapshots`, which draws the design snapshots in light and dark into a new temporary folder, on macOS only, never committed.

- **CI.** `ci.yml`'s `linux` job runs `make check` on every pull request into `main`; its `macos` job runs `make check` on tags `v*` and by hand; both fetch the whole history, so the API-break check finds the last tag. `pull-request.yml`'s `metadata` job runs `scripts/conventions.sh pr` (title, branch, commit subjects, the template's sections) whenever a pull request is opened, updated or edited.
  Each job first writes the `KEEL_PRODUCT_NAMES` secret, kept in Actions and Dependabot secrets, to a private file for `KEEL_PRODUCT_NAMES_FILE`, never printing it; without it, a pull request from a fork notes the skip in its summary and every other run fails.
- Add a job only when it catches something `make check` can't. Every job sets `timeout-minutes`, and actions are pinned by commit SHA; Dependabot proposes their updates monthly.
- **A red check is information.** Read the log and fix the cause. Don't re-run a failed job hoping it passes.

## 11. Parallel agents

- **At most eight agents** work at the same time.
- **Each agent owns one ticket, one topic branch and one git worktree**, created from a freshly fetched `origin/main`, never from the main checkout's state. A harness-made worktree may start elsewhere: create your branch from `origin/main` yourself.
- **Start a ticket only when every dependency in its `PLAN.md` row is merged into `main`.** Never build on an unmerged branch. A gated pull request waits for sign-off: report it and move on to independent work.
- **Stay inside the ticket.** Hot files: `Package.swift`, `Package.resolved`, `spec/design/`, the error registries, `CHANGELOG.md`, §3 and the CI workflows. Keep edits to them minimal; registries stay sorted by name. Merge `origin/main` before opening the pull request and re-run `make check`.
- **Keel and a consumer.** A Keel change lands and is tagged first; the consumer's pull request then bumps its exact pin. To try an unmerged Keel change in a consumer, use `swift package edit` or a local path in an uncommitted manifest, and never commit it.
- **The orchestrating session** assigns tickets, opens, labels and merges pull requests, and relays sign-off requests, asking the owner everything at once. Ticket agents push their branch and write the pull request body to a file.
- **Each agent's final report** gives the branch or pull request, check results, gates touched, open questions and follow-ups. In a gated area an unclear requirement goes to the owner; elsewhere take the safer reading and say so.
  Remove your worktree, its build output included, as soon as its branch is merged or handed off.

## 12. Local environment

**Real data**, the rule card. `.claude/settings.json` denies Claude Code reads and edits of the agent-host configuration files as a backstop, not as the rule.
1. Never open, list, copy or change a real agent host's configuration (Claude Code, Codex, Claude Desktop, Cursor), a consumer app's data, support or container folder, or the keychain.
2. Tests, examples and samples take a disposable home folder under the temporary directory and inject it; nothing defaults to the real home folder.
3. Never copy a real file name, configuration entry or path from this Mac into a fixture, test, log, snapshot, pull request or commit.

- **Repository.** The checkout belongs outside iCloud-synced folders. Worktrees go in `~/keel-work/<short-title>`.
- **GitHub.** This Mac's active `gh` account may be another one. Run every `gh` command as `scripts/gh.sh ...`, which uses the owner's token and refuses when GitHub reports another login. Never switch the global account.
  Commits use the owner's name and personal email from this repository's local git config, never a global work identity; before a push, check that each new commit's author is that identity.
- **Signing.** Release keys and signing identities stay on the owner's Mac. Never export, commit or print key, certificate or keychain material.
- **What agents never do on this Mac:** launch an app, open a window or show a dialog; register a login item; install or update an app; push a tag or publish a release.
- **Stop what you started.** Stop every `swift` process or server you started, and check with `pgrep` that none is left before reporting.
- **Remove only what you created**, by exact path. Never clean anything machine-wide: shared caches, other repositories, keychain items, system settings. Keep SwiftPM and Xcode caches at their shared defaults, never in a scratch or per-ticket folder.

## 13. Where to look when stuck

- What to build and why: `PLAN.md`, with the tickets and their dependencies. What a behavior must do: `spec/<area>/`. Why a seam looks as it does: `spec/decisions/`.
- A package's rules and gotchas: its `AGENTS.md`. Working a ticket, verifying it and knowing it's done: `docs/agent-guide.md`. How an app adopts Keel: `README.md`. Commands: `make help`.
- Still unclear, or the answer would change a gated area: ask the owner. Don't guess.
