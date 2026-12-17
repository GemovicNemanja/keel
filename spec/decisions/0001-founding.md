# 0001 The founding choices

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions, Rules, Public API, Design, Distribution

## Context

Keel starts as the shared base of a small family of Mac apps. The first consumer is a Swift app that adopts every package; a second founding consumer has a Rust core and a Swift shell and adopts parts later; further Mac-first apps follow. Before any package exists, the choices below fix what Keel is, how it is consumed and what it may never hold. They are restated here in Keel's own words so that this public repository depends on no consumer's private records. `PLAN.md` §8.1 says where each lands.

## Decisions

### 1. Generic building blocks only

Keel holds what several apps share and none of any one app's logic. No file in the repository, no commit message, branch name or pull request names a consumer, its tickets, its spikes or its decisions, or uses a word that only makes sense in one consumer's domain. A behaviour that differs per app is a parameter, a hook, a profile, a catalogue entry or a configuration value. Consumers are described generically ("the first consumer app", "a consumer with a Rust core and a Swift shell"); which consumer change each Keel ticket serves is recorded in that consumer's own plan.

- **Why:** the repository is public, while its consumers may stay private until their own releases; and a building block that knows its caller cannot serve the next one.
- **Enforced by:** `make conventions`, which refuses the consumers' names (read from a private list kept outside the repository and, in CI, from a secret, so nothing public names or hints at them), consumer ticket identifiers and domain words (`AGENTS.md` non-negotiable 2).

### 2. Each consumer keeps its core; Swift for Mac-first apps

Each consumer keeps its own core in its own language. Keel holds what they share: Swift packages, language-neutral contracts with conformance corpora, and repository, release and update tooling. Every generic Swift utility (MCP server, strict YAML, atomic writes, file watching, settings with comment-preserving write-back, agent-host configuration, updater, fixture loader, snapshot renderer) lives in Keel from the start and is never incubated in a consumer. A new Mac-first app defaults to a Swift core on Keel's packages. Keel adds a Rust crate only when a Rust consumer asks for one.

- **Why:** rewriting a working core is the costliest option, while the parts that are truly shared are generic and small enough to port once.

### 3. A layered, data-driven design configuration

The whole look is data. Keel ships one default configuration file; every app that imports Keel draws with it unless it registers its own file in the same format. Every value that file sets takes effect at once, and every value it leaves out is still read from Keel's default, so an override can be one colour or a whole design language. The format is plain JSON with a published JSON Schema and a format version, so consumers in other languages read the same files and run the same layering corpus. The contract is `spec/design/README.md`.

The default values come from the design canvas: the solid design everywhere, with the cooler blue-grey dark palette, and glass only on the menu bar panel and its segmented switch, with solid fallbacks under Reduce Transparency and Increase Contrast.

- **Why:** two apps that share a look should share the values, not copies of them; and an app that wants its own look should change data, not fork code.

### 4. Apache-2.0, public from the start

Keel is public from its first push, under the Apache License 2.0 with a `NOTICE` file. Bundled third-party files (fonts, icons) keep their own licences, listed in `THIRD_PARTY_NOTICES.md`.

- **Why:** others can build on it, and consumers' private repositories, public mirrors and CI resolve it without a credential.

### 5. macOS 15 floor

Every package declares macOS 15. A piece that needs a newer API (the macOS 26 glass material first) checks availability at run time, says so, and falls back to a macOS 15 behaviour that its tests cover. Pure packages also build and test on Linux.

- **Why:** a consumer's own floor may be lower than the newest macOS; the floor costs little, since only the glass material needs macOS 26.

### 6. 0.x versioning until both founding consumers use Keel

Keel versions as 0.x while its API settles. A breaking change bumps the minor version and carries migration notes in `CHANGELOG.md`; a new capability or a fix bumps the patch. 1.0 is tagged once both founding consumers ship on Keel, the first in its own 1.0, and the public API has had its review; from then on only a major version breaks. Consumers pin an exact version, so every bump is a reviewed change in the consumer.

- **Why:** the API is shaped by its first real uses; promising stability before two consumers have used it would freeze mistakes.

### 7. Agent-host Connect edits configuration files directly

Connecting an app's MCP server to an agent host is done by editing that host's configuration file directly (Claude Code `~/.claude.json`, Codex `~/.codex/config.toml`, Claude Desktop's configuration file, and other hosts once a host walk records their file), not by running a host's own command. Each edit keeps every byte it does not own, including order and comments, takes a backup before the first edit, replaces the file by rename keeping its permissions, and reads the result back to check that it still parses. The host catalogue is data (`spec/hosts/hosts.json`).

- **Why:** a host's command may be absent, slow or interactive, while a careful text edit works the same for every host and can be undone.

### 8. The signed-tag updater

Apps update without an update feed: the app finds the newest `v<version>` tag of its public repository with `git ls-remote`, verifies the tag's SSH signature against the allowed signers it carries, downloads that tag's release zip, checks it against the hash the signed tag names and against its `.sha256`, and installs only a bundle that the installed app's Developer ID designated requirement and Gatekeeper accept. A rollback restores the old bundle, and the next check skips the version that rolled back. `KeelUpdater` and `tooling/update` hold the generic parts; each app supplies its product file and its swap hooks.

- **Why:** a feed is one more service to run and sign; signed tags put the trust in keys the app already carries.

## Consequences

- `scripts/conventions.sh` enforces decision 1 and the macOS floor of decision 5.
- Every package is added under decision 2's rule: a consumer change ready to use it.
- The Design gate covers `spec/design/**` (decision 3); the Distribution gate covers the updater and release scripts (decision 8).
- `README.md`, `AGENTS.md` §9 and `PLAN.md` §4 state the versioning of decision 6.
