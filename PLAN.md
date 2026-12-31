# Keel — plan

> **Status:** proposed · 2026-12-17 · waiting for the owner's review
>
> This is the single source of truth for what Keel builds: its purpose, its packages, the design system, versioning, quality and the delivery sequence. Its founding decisions are decision record 0001 ([`spec/decisions/0001-founding.md`](spec/decisions/0001-founding.md)); §8.1 says where each lands. Keel names no consumer: it speaks of the first consumer app, a consumer with a Rust core and a Swift shell, and later apps. Which consumer change each ticket serves is recorded in that consumer's own plan.

**Contents**

0. Purpose and principles
1. Consumers and sequencing
2. Package layout: the packages, the tooling, the corpora
3. The design system
4. Versioning and consumption
5. Quality
6. Delivery plan: working rules, tickets K0 to K37, what a consumer needs when
7. Later
8. Decisions and open questions

## 0. Purpose and principles

### 0.1 What Keel is

Keel is the shared base of the owner's Mac apps: a public repository of Swift packages, language-neutral contracts and conformance corpora, and repository, release and update tooling. A product that builds on Keel starts with a tested design system, a stdio MCP server, a strict YAML reader, an atomic writer, a file watcher, a settings model, agent-host Connect, a signed-tag updater, a release pipeline and the check loop, and writes only what is its own.

| Layer | What it holds | Who uses it |
|---|---|---|
| Swift packages | The products of §2.1 | The first consumer app first; later Swift-core Mac apps; the Swift shell of a consumer with a Rust core, for the design and Mac-edge packages |
| Contracts and corpora | `spec/`: schemas, the design configuration, YAML profiles, JSON-RPC transcripts, JSON Schema cases, host configs | Every consumer's tests, in any language, Rust included |
| Tooling | `tooling/`: repository, public mirror, release, update and install scripts, each reading a per-product file | Every consumer, vendored by `tooling/sync.sh` |

### 0.2 Principles

1. **Generic only.** Nothing in this repository names a consumer, its tickets, its spikes, its decisions or its domain. `make conventions` refuses every consumer's product name, read from a private list kept outside the repository, in every tracked file, consumer ticket identifiers everywhere, and each consumer's domain words in code and contracts. A behaviour that differs per product is a parameter, a profile, a catalogue entry or a configuration value, never a branch on a product name.
2. **Data-driven design.** What can be data is data: the design system's whole look (§3), the YAML rule profiles, the host catalogue, the settings catalogue's shape, the release product file. Data files carry a format version and a published JSON Schema, so non-Swift consumers read them too.
3. **No consumer, no code.** A package, public symbol, parameter or option lands only with a consumer change ready to use it, described generically in the Keel pull request's Consumer section. A package whose last consumer need is dropped is removed in the next breaking release. Nothing is scaffolded for later (§7 holds what waits).
4. **A stable public API.** The public surface is as small as the consumer needs: cross-target internals use `package` access, never `public`. Every public symbol has a doc comment and a test. A change to a public symbol, schema or corpus outcome is a Public API change (§6.1) and follows the versioning of §4.
5. **Semantic versioning, 0.x first.** Annotated, signed tags `v<major>.<minor>.<patch>` on `main`. Keel stays at 0.x while its API settles: a breaking change bumps the minor version and carries migration notes. 1.0 comes once both founding consumer apps ship on Keel, the first consumer in its own 1.0 (K22); from then on only a major version breaks. `CHANGELOG.md` lists every change a consumer sees.
6. **macOS 15 floor.** Every package declares macOS 15. A piece that needs a newer API checks availability at run time, says so in its doc comment and in §2.1, and falls back to a macOS 15 rendering or behaviour that its tests cover. Pure packages also build and test on Linux.
7. **Never touch real data or real configs.** Tests and tools take an injected home folder, file system and clock. No test reads or writes a real agent-host config, a real login item, a real keychain item or a real data folder.
8. **Platform code at the edges.** AppKit, SwiftUI, Security, ServiceManagement, CoreServices (FSEvents) and Carbon (hotkeys) appear only in the Darwin packages named in §2.1. Pure packages take bytes and values.
9. **Contracts before code.** Each package with a data contract (corpus, schema, catalogue, configuration) merges the contract first, then the code that passes it.

## 1. Consumers and sequencing

### 1.1 Consumers

| Consumer | Language of its core | What it takes from Keel | When |
|---|---|---|---|
| The first consumer app | Swift | Every Swift package of §2.1, the contracts and corpora, all tooling | First; each package as the consumer change that needs it starts (§6.3) |
| A consumer with a Rust core and a Swift shell | Rust core, Swift shell | First the design and Mac-edge packages for its shell, the tooling, the corpora for its Rust tests; later perhaps the release and update tooling | Only after Keel is built and tested in the first consumer; it plans its own adoption (§7.1) |
| Later Swift Mac apps | Swift, the default for Mac-first products | Whatever they need, from the first commit | When each starts (§7.2) |
| Non-Mac projects | Any | `tooling/repo`, `tooling/public` and the rule-file structure only | When each starts |

### 1.2 Sequencing

- **The first consumer first.** Every Keel package is built for a named need of the first consumer and lands, with its tag, before the consumer change that needs it starts (§6.3). Keel's work is sequenced so the consumer never waits: while it writes its contracts and no product code, Keel's contracts and its first packages land; the other core packages land beside its engine work, which uses no Keel package.
- **The Rust-core consumer after the first has proven Keel.** It is a live product whose installed copies update themselves, so it plans its adoption in its own repository, only after Keel is proven in the first consumer. Nothing in Keel waits on it, and Keel never changes it.
- **Seeding, not moving.** Keel is seeded by porting and copying from the founding consumers' existing code and scripts; the file-for-file notes, with paths and line counts, are kept in the first consumer's plan. Each origin keeps working untouched until it chooses to adopt a piece.

## 2. Package layout

### 2.1 The packages

One SwiftPM package at the repository root (`Package.swift`, tools version 6.0, Swift 6 language mode with strict concurrency, `platforms: [.macOS(.v15)]`), with **one library product per target**. A consumer builds only the products it names. Keel has no third-party dependency, so a consumer inherits none; record 0008 keeps the official MCP Swift SDK out of the package graph and uses it only as a test client.

Origins follow the reuse study behind Keel, kept with the first consumer's planning: **Copy** (existing Swift; names and constants change, logic does not), **Port** (an existing Rust implementation's design and test cases rewritten in Swift), **New**. The file-for-file notes for each Copy and Port are kept in the first consumer's plan. Sizes are estimates of Swift source lines; the tickets confirm them in `scripts/budgets.tsv`.

| Product | Provides | Origin | Depends on | Floor and platforms | First need | Size |
|---|---|---|---|---|---|---|
| `KeelFixtures` | Spec fixture manifests: the five input forms, collect-all `check_cases`, JSON pointer helpers, `enum_matches`; an empty or missing manifest fails; the spec folder injected. Also the conformance-suite runner consumers call (§5.3) | Port, with the manifest convention | - | macOS 15, Linux | The first consumer's shared fixture loader and every test target | ~300 |
| `KeelYAML` | Strict YAML subset with byte spans; refuses anchors, tags, merge keys, duplicate keys, `yes`/`no` and ambiguous scalars; a **profile** of rule switches (null, exponents, plain dates, colons in flow scalars, multi-line flow and scalars, folded scalars, keep chomping, the byte-order mark, and the split of refusals into error kinds, tab indentation among them; `spec/yaml/`) chosen by each consumer; errors as a closed error kind each consumer maps to its own diagnostic codes | Port | - | macOS 15, Linux | The first consumer's parser stages up to YAML; its settings reader | ~800 |
| `KeelJSONSchema` | JSON Schema 2020-12 subset validator (34 keywords plus 4 annotations) with the failing pointer; self-contained `$defs` bundling with collision-free names | Port (the origin's regular-expression lookahead workaround goes: Foundation's regular expressions have lookahead) | - | macOS 15, Linux | The first consumer's MCP argument validation (`-32602` with the pointer), the input and output schemas of `tools/list`, its byte guard | ~500 |
| `KeelMCP` | Stdio MCP server: newline-delimited JSON-RPC, logs on stderr, exit 0 on EOF or broken pipe; the handshake era (`2025-06-18`, `2025-11-25`) and the stateless era (`2026-07-28`, `server/discover`); faults with pointers, `ping`, call-before-initialize, notifications ignored; registry-driven `tools/list` with annotations and cursors; argument validation before dispatch; `structuredContent` mirrored as one text block; guidance assembly (orientation as `instructions`, contents first with byte sizes, sections by id, caps). Server identity, revisions, the registry and the guidance sections are parameters | Port; the stateless era is New | `KeelJSONSchema` | macOS 15, Linux | The first consumer's MCP transport, eras, faults and envelope, its guidance and its CLI's stdio loop | ~650 |
| `KeelSettings` | Settings catalogue model: classes, kinds, combine rules (`most_specific`, `smallest`, `strictest`), strict direction, the what/example/why block; comment-preserving write-back as line edits (change a value, place a missing key after its mapping, retry a failed write-back) | Port of the model and the line-edit primitives | `KeelYAML` | macOS 15, Linux | The first consumer's settings model, combine rules and write-back, and declines written back with a comment | ~450 |
| `KeelText` | Inert-text escaper (control, format and bidirectional characters) and a link-scheme allowlist; a bounded line diff with hunks over `Array.difference(from:)` | Port of the escaping rule and the diff with its tests | - | macOS 15, Linux | Making text from files inert in MCP results; the diffs of schema operations; before and after in a review list | ~200 |
| `KeelAgentHosts` | The host catalogue (`spec/hosts/hosts.json`: config paths, file formats, entry shapes, executable folders, the agent argument) and detection without starting anything; adding and removing one server entry by direct text edit that keeps order and comments: Claude Code `~/.claude.json`, Codex `~/.codex/config.toml`, Claude Desktop `~/Library/Application Support/Claude/claude_desktop_config.json`, Cursor and other hosts once a host walk records their file; a `.before-<product>` backup before the first edit, replace by rename keeping permissions, a read-back check that the file still parses, moved-path rewrite. Home folder and file system injected | Port, adding removal, Claude Desktop, Cursor and the moved-path rewrite; candidate folders become catalogue data | - | macOS 15, Linux | The first consumer's Connect and Disconnect, removing every connection, "update connections", and host cards in its setup and connections views; its host walk | ~550 |
| `KeelFiles` | Atomic write: directory-identity walk, no symlinks, temporary file, `fsync`, rename or hard link for no-replace, verify, directory `fsync`, leftover sweep; a cross-process advisory lock (`flock`) the origin lacks; a crash-point hook for injection tests | Port of the generic part; the lock is New | - | macOS 15, Linux | The file steps of the first consumer's managed write; its crash-safety test; backup and trash writes | ~350 |
| `KeelWatch` | File watching: an FSEvents stream created directly, the flag table, debounce, a rescan on lost events, a periodic stat check, a wake hook the app calls | Port of the generic parts | - | macOS 15 (Darwin only) | The first consumer's watcher; its reconcile stays its own | ~400 |
| `KeelUpdater` | The signed-tag updater's Swift side: check schedule, cursor, outcome codes, skip after a rollback; staged-bundle verification against the installed app's team and designated requirement, then Gatekeeper; it runs `tooling/update`'s scripts with the product file. Per-product hooks for what the app shows | Port, without the origin's background daemon | `KeelMacEdge` | macOS 15 (Darwin only) | The first consumer's update check, verification and outcome codes; the consumer keeps the setting, the menu and its review rows | ~550 |
| `KeelMacEdge` | Global hotkey with a test stand-in; login item kept in step with a setting over `SMAppService.mainApp` (never repeats a refused registration, never re-enables one the person switched off); only an installed copy (`/Applications`, `~/Applications`) touches the login item, a build-folder copy shows a note; the offer to move a copy into Applications; window management for a menu bar app: one window per surface, placement, cascade and the opening screen, activation and re-keying, a window kept above other apps through a system dialog, the keyboard handed on when a window closes, refitting at the next turn (`spec/windows/`, record 0010); the shell's plumbing: login-launch detection, `LSUIElement`, URL hand-off and launch arguments, `SIGPIPE`, a pinnable interface clock, System Settings panes, the pasteboard and folder panel, the presence step (LocalAuthentication with the password fallback) and the drag-in helper panel beside System Settings | Copy (hotkey, move question, window management, shell plumbing); Port (login item, placement, installation, presence step) | - | macOS 15 (Darwin only) | The first consumer's global hotkey; its login item, with development builds never registering one; the move to Applications in its setup; the second founding consumer's windows, on its move to Keel; a Swift shell's launch and system plumbing | ~1,950 |
| `KeelDesignConfig` | The design configuration (§3): its schema, Keel's default file, loading an app's override file over it key by key, validation with diagnostics, the resolved values; the data hue families and each hue's solid steps, derived by blending the hue over the surface in each appearance, and the fill of a part over a limit | New; values from the design canvas | - | macOS 15, Linux | The token values the first consumer would otherwise hold: it draws with Keel's default and ships no override file; its design gate checks the default | ~900 |
| `KeelDesign` | The SwiftUI design system (§3): theme from the resolved configuration, Inter, type scale, spacing, radii, metrics, text and layout primitives, tooltip, glyph grid, generic window parts, rows, buttons, badges, the segmented switch and the menu panel with the glass rule and its solid fallback, laid over the system's own panel material, and the motion system (§3.4) | Copy of an existing Swift shell's theme, glass, glyph, part, text and formatting files, after cutting its product import; the product's own glyph and parts stay behind | `KeelDesignConfig`, `KeelText` | macOS 15 | The first consumer's menu bar panel and menu, its quick-log panel, its window shell and every interface change after | ~2,900 |
| `KeelCharts` | A tracked value's charts on Swift Charts, drawn with the resolved design (§3.4, `spec/design/README.md` section 18): goal tracks and rings with a pace tick, bars with gaps and goal lines, lines with a trend broken at gaps, calendar grids whose day states differ by shape, metric tiles, legends; stacked bars, week strips, streak badges, tiles and runs, a consistency tile, bar rows, range bars and dot strips; grouped bars, count circles, a segment meter, dot rows and bars under a line; then the chart system the canvas redrew: every mark on a hue's solid steps, never opacity, a past bucket a step under today, a dashed slot for no entry, the part over a limit in its own fill, two measures on two stacked panels, a mix bar, and the card every chart sits in; each one VoiceOver element with the app's summary sentence and an accessibility chart descriptor (record 0011) | New; designs from the canvas | `KeelDesign`, `KeelDesignConfig` | macOS 15 (Darwin only) | The first consumer's dashboards, menu tiles and widgets | ~3,900 |
| `KeelSnapshots` | Offscreen rendering for snapshot tests: draws a view in light and dark at a given size and appearance with no window reaching the screen; a stage that puts a backdrop behind glass, with room and a shadow round the surface; tables made before drawing; motion frames at a spring's progress and live frames of a motion as it runs, on an injected clock; the images' index | Copy | - | macOS 15 (Darwin only), test support | The first consumer's `make snapshots`, from its first menu image on | ~500 |

- **Merged and split from the study.** The study's hosts package and the host catalogue are one product, `KeelAgentHosts`: the catalogue is data (`spec/hosts/hosts.json`) that any language reads, and one Swift package reads it. The study's Mac-app package is named `KeelMacEdge`. File watching is its own product, `KeelWatch`, beside `KeelFiles`, because FSEvents is Darwin-only while the atomic writer also builds on Linux. The design configuration is its own pure product, `KeelDesignConfig`, so the layering is tested on Linux and read by code that draws nothing.
- **What Keel leaves to each product.** The study's "Pattern" rows stay in each product: the encoding stage and frontmatter split, surgical span edits, revision digests, scanning and reconcile, settings scopes and broken-file rules, protected-settings judging, requests, identifiers, the one-way app core, the menu bar host. Window raising rules moved into `KeelMacEdge` (record 0010).
- **Swift source total:** about 12.5k lines (about 6.4k of packages, 2.2k of design and 3.9k of charts), with about 7k of tests, estimates the tickets confirm.

### 2.2 Contracts and corpora

`spec/` is the single home of every contract; packages implement it and consumers' tests run its corpora.

| Path | What it holds | Lands with |
|---|---|---|
| `spec/README.md` | Areas, the fixture-manifest convention, schemas first, versioning of data files | K0 |
| `spec/conventions/` | `fixtures.schema.json`, `diagnostic.schema.json` (severity with `info`, span, pointer, line and column, fix; the code registry in its `$defs`), `settings-catalogue.schema.json`, `surface.schema.json`, `error-registry.schema.json`, `crash-points.schema.json`; valid and invalid samples of each in `fixtures/` | K3 |
| `spec/yaml/` | The rule table, one profile per consumer named by what it allows, the valid and invalid corpus | K5 |
| `spec/jsonschema/` | Validator cases: schema, instance, expected failure pointer | K11 |
| `spec/jsonrpc/` | MCP conformance transcripts for both eras: faults, negotiation, paging, validation, mirroring | K12, K13 |
| `spec/hosts/` | `hosts.json` (the catalogue), config-edit fixtures (before, after, backup), `clients.md` (recorded host behaviour by host version), `client-walk.md` (the owner's host walk and the transcript wrapper) | K18 |
| `spec/windows/` | A menu bar app's windows: surfaces and snapshots, placement, fitting and the keyboard (`README.md`) | K25 |
| `spec/files/` | The atomic write, the temporary-name rule, the leftover sweep and the lock (`README.md`), and the write's crash points (`crash-points.json`) | K8 |
| `spec/design/` | The design configuration contract (§3): `README.md`, `design.schema.json`, `default.json`, `examples/`, the layering corpus in `fixtures/` | K14 |
| `spec/update/` | The updater's outcome codes, the product file's schema, the flag contract of each script | K20 |
| `spec/state-register/` | The state register's schema and samples: what a product keeps outside the person's files, edits in other programs' files and registers with the system | K23 |
| `spec/decisions/` | Keel's decision records, immutable once merged | K2 |

Cases are seeded from the origins' own tests where they exist (fixture loader, invalid YAML, validator, MCP faults and negotiation, host edits); the first consumer's plan lists which. A corpus outcome is a contract: a consumer that fails a case has found a bug in itself, never a reason to edit the corpus. Changing an expected outcome is a breaking change (§4.3).

### 2.3 Tooling

Vendored into each consumer by `tooling/sync.sh <version>`, which copies the tooling at that tag into the consumer's `scripts/keel/` with `scripts/keel/SHA256SUMS`; the consumer's conventions check refuses a vendored file whose hash differs. No submodules or subtrees: plain files work in every worktree and every public export.

| Folder | Holds | Origin | Product file keys it reads |
|---|---|---|---|
| `tooling/repo/` | Hooks (refuse a commit on the protected branch, run `make check`, check the subject), the pull request template, CI workflow templates, the conventions runner over a per-repository rule file, `gh.sh`, `merge-pr.sh`, `size.sh` with `budgets.tsv`; the shared rule texts (`rules/`) with the runner's `rule-text` and `state-register` verbs (K23) | Copy, merged from both founding consumers' scripts | Protected and integration branches (one consumer merges into `dev`, then `dev` into `main`; another merges straight into `main`), the GitHub account, the rule file |
| `tooling/public/` | Public-mirror export, publish and check; leak scan; private blocks; derived `ARCHITECTURE.md` and `ENGINEERING.md` | Copy of the newest export, which rewrites spike links | Manifest, mirror URL, head files |
| `tooling/release/` | Release build, signing with an explicit designated requirement, notarization, stapling, bundle checks, the zip and its `.sha256`, the signed `v<version>` tag naming the zip's hash, the GitHub Release | Copy, adapted | App name, bundle identifier, team, helpers and extensions to sign, where the version is read, mirror and releases URLs, tag trailers (`<Product>-Release`, `<Product>-Zip-SHA256`) |
| `tooling/update/` | `auto-update.sh` (check, fetch one tag, verify it against the allowed signers, download, two hash checks, stage), `update.sh` (swap by rename, roll back, reopen, outcome file), `install.sh`, `uninstall.sh` | `auto-update.sh` and `install.sh` Copy; `update.sh` and `uninstall.sh` Port, keeping the generic part | The release keys above, cache and support folders, and the swap's **hooks**: before the swap, the health check that decides installed or rolled back, after a rollback; for uninstall, the product's own removals |

The per-product file is plain data (`<product>.keel.json`, schema in `spec/update/`). A boolean "drain a helper" is not enough for the swap: the origin's health check is its helper answering as the new version, so hooks are commands the product supplies, and a product with no helper designs its own health check.

### 2.4 Repository layout

```text
keel/
  AGENTS.md  CLAUDE.md -> AGENTS.md  docs/agent-guide.md  PLAN.md  README.md
  CHANGELOG.md  LICENSE  NOTICE  THIRD_PARTY_NOTICES.md  Makefile  Package.swift
  Sources/<Product>/   Tests/<Product>Tests/   spec/   tooling/   scripts/   .githooks/  .github/
```

`scripts/` holds Keel's own checks (conventions, budgets, the API-break check); `tooling/` holds what consumers vendor. There is no `crates/` folder: a Rust crate is added only when a Rust consumer asks for one (§7.3).

## 3. The design system

### 3.1 What it is

`KeelDesignConfig` and `KeelDesign` are the look the founding consumers share and any later app may take or change. The whole look is data: one configuration file defines colours, type, spacing, radii, metrics, the glass values and the glass rule. Views take every value from the resolved configuration and never from a literal. The contract, with the schema, the token list and the layering corpus, lives in `spec/design/` (`spec/design/README.md` is its entry point, drafted with the skeleton and signed off with K14); this section says what the packages do and does not restate it.

### 3.2 The configuration and its layers

- **One default.** Keel ships one default configuration file, `spec/design/default.json`, bundled in `KeelDesignConfig`. Every app that imports Keel uses it by default.
- **An app's own file.** An app may register its own configuration file in Keel's format. Every value it sets overrides the default at once; every value it leaves out is still read from Keel's default. An override can be one colour or a whole design language.
- **Merge rule.** By key path: an object merges key by key; a leaf or an array replaces the default whole. An override cannot delete a key. An unknown key, a wrong type or an out-of-range value is a diagnostic naming the key path, and that key resolves to the default; the app's tests run the design conformance suite (§5.3), so an invalid override never ships.
- **Immediate.** Views read the resolved configuration through the environment, so registering a file takes effect on the next render, without a rebuild of Keel or a restart.
- **Plain data.** JSON with a published JSON Schema and a `formatVersion`, so non-Swift consumers (a plugin written in JavaScript, for one) read the same files. The layering corpus (default, override, expected resolution) lets any language prove it resolves the same way.
- **Versioned like any data file.** A change that makes a valid override file invalid, or changes what one means, takes a new `formatVersion`, and the old version still reads (§4.3).

### 3.3 The default values

The default values come from the design canvas: the token set the founding consumers draw with, light and dark, the cooler blue-grey dark palette and the menu glass values of decision record 0001. K14's pull request records each value beside the canvas role it comes from. A default value changes on the canvas first, then in `default.json`, under the Design gate, because it changes every consumer's look.

Keel's keys are neutral. The canvas and the consumers' code use their own names for the same values; the record of which canvas token and which consumer name each key was seeded from is product-specific, so it is kept in the first consumer's plan, never here. K14 checks it is complete against `default.json`.

| Group | Roles (names only; values live in `default.json`) |
|---|---|
| Chrome, light and dark | canvas, surface, inset, raised, edge, control-edge, ink, body, muted, action, action-text |
| Status tones | ok, warn, danger, each with its background; danger border, danger fill, on-danger |
| Quoted content | the tinted surface, rule, border, label and ink for content quoted from a person's files |
| Data hues | ten hue families (sky, blue, indigo, violet, pink, fuchsia, teal, cyan, green, lime), the same family in light and dark, each with solid steps blended over the surface, never opacity; the fill of a part over a limit; for data only, never for text or judgement. The accent, the status tones and the interface greys are never a data hue; the three earlier hues (amber, orange, slate) keep reading, deprecated (K29) |
| Type | family (Inter, bundled, its four faces), the monospaced face, the type scale |
| Measures | spacing steps, radii, edge width, title bar and footer heights, row heights |
| Glass | the menu panel's tint, border and inset highlight in light and dark; the segmented switch's track, border, selected pill and shadow in light and dark |
| Glass rule | the surface roles allowed to be glass: by default only the menu bar panel and its segmented switch |
| Motion | the five motion tokens' springs, a pressed button's look, the Reduce Motion fades, the tooltip's fades, how far an arriving view travels, a loader's turn (record 0009) |

### 3.4 Components

Components are generic: they take words, glyphs and actions from the app and draw them with configuration values. None holds a sentence a person reads.

| Component | What it covers | Notes |
|---|---|---|
| Window chrome | Title bar, sidebar, footer with leading and trailing buttons, the footer of a decision confirmed with Touch ID by its stage, panes, sheets, scrolling body, canvas width layout | Always solid |
| Rows | List row, fact and property rows, quiet note, notice and status line | Rows inside the glass menu are unchanged |
| Buttons | Primary, secondary, quiet, destructive, small pill, icon button, footer link, whole-label style | Disabled states keep 4.5 to 1 contrast |
| Badges | One per status tone, on its own fill, with a word or glyph | Colour never carries meaning alone |
| Segmented switch | Solid in windows; glass in the menu panel | Glass values from configuration |
| Menu panel | The panel opened from the menu bar icon: the configured tint over the system's own menu bar panel, which draws the material, corner, edge and shadow (`spec/design/README.md` §7.4, record 0009) | Solid with Reduce Transparency; with Increase Contrast the tint thickens and the switch is solid; offscreen, a fixed backdrop stands in for the material and Keel draws the corner, border, inset highlight and shadow |
| Motion | Five tokens (select, state, reveal, list, press) resolved from the configuration, with their Reduce Motion fallbacks: the switch's two-edge travel, rows arriving and leaving, reveals and pages, counts rolling, the pressed look, the tooltip's fade, a loader's turn (§7.5) | Never animated: keyboard focus, hover, a running time, the appearance flipping, a window or the menu panel opening |
| Glyph grid | Path data in the canvas's SVG form on its 16 point grid with 1 point lines and 20 point drawings; a view that scales a glyph and fills or strokes each part | The generic icon set is Wonder's icons (MIT, notice in `THIRD_PARTY_NOTICES.md`); each product's own glyph stays in the product |
| Text and layout | Greedy line breaking, line box, whole points, shared line, tooltip, number and date formatting helpers | Formatting takes the locale as an argument |
| Charts | `KeelCharts` (record 0011): goal tracks and rings, bars, lines with a trend, calendar grids, metric tiles and legends, then stacked bars, week strips, streaks, a consistency tile, bar rows, range bars and dot strips, then grouped bars, count circles, a segment meter, dot rows and bars under a line; then the redrawn chart system (K29 to K37): solid steps, the no-entry slot, the over-limit fill, two measures on stacked panels, the mix bar and the chart card | A gap is never a zero; an open period is drawn as so far; states differ by shape; every chart is read by the app's summary sentence; no mark is drawn with opacity; only the part over a limit takes the over-limit fill, which is never a hue |

- **Accessibility.** Every component takes an accessibility label from the app, has keyboard focus where it acts, and keeps its contrast in both appearances; the snapshot suite draws each in both accessibility fallbacks.
- **Fonts.** Inter's faces are bundled as resources and registered at first use; its licence (SIL OFL 1.1) is in `THIRD_PARTY_NOTICES.md`.

## 4. Versioning and consumption

### 4.1 Releases

- Every release is an annotated `v<major>.<minor>.<patch>` tag on `main`, signed with the owner's existing SSH signing key, with a `CHANGELOG.md` section listing Added, Changed, Breaking (each with what a consumer changes), Fixed. No release without a changelog entry.
- **The signing key.** Keel has no release key of its own: the owner's existing SSH signing key signs every tag, and consumers pin those tags (§4.2).
- **0.x while the API settles.** Keel's first releases are `v0.<minor>.<patch>`. A breaking change bumps the minor version, with migration notes in its Breaking entries; a new capability or a fix bumps the patch.
- Releases are small and frequent: a Keel pull request that a consumer change waits on is tagged when it merges.
- **The chart system's two releases.** 0.4.0 holds K29 alone, the hue families, their solid steps and the over-limit fill, so a consumer moves its colours before any chart changes. 0.5.0 holds K30 to K37, the chart restyle, tagged once all eight are merged and QA has passed, because they redraw one system together; this is the one exception to tagging each pull request as it merges. Each is a minor version, since each breaks.
- **1.0** is tagged once both founding consumer apps ship on Keel, the first consumer in its own 1.0, and the public API has had its review (K22). From then on only a major version breaks, a new capability bumps the minor and a fix the patch.

### 4.2 How consumers depend

- **Swift.** `.package(url: "https://github.com/<owner>/keel", exact: "<version>")`, with `Package.resolved` committed. An exact pin makes every bump a reviewed pull request in the consumer, which matters most while a 0.x minor may break. A path dependency on a local checkout is never committed; it breaks CI and every other worktree.
- **Tooling.** `tooling/sync.sh <version>` (§2.3); the consumer's conventions check verifies `SHA256SUMS`.
- **Corpora.** Swift consumers read them through `KeelFixtures` at the pinned version; non-Swift consumers vendor them with `tooling/sync.sh`.
- **A bump is a consumer pull request.** It names the Keel version range, applies the CHANGELOG's Breaking steps, and passes the consumer's whole check loop. The consumer's own gates apply again, such as its distribution or security gate for a bump that changes the updater.
- **Keel is public from the start**, so consumers' private repositories, their public mirrors and their CI resolve it without a credential.

### 4.3 How breaking changes ship

- **Swift API.** Before 1.0 a breaking change bumps the minor version; from 1.0 the major. After 1.0 a symbol is deprecated with a replacement for at least one minor version before it goes. `make check` runs SwiftPM's API-break diagnosis (`swift package diagnose-api-breaking-changes`) against the last tag and fails on an unannounced break, one with no Breaking entry in `CHANGELOG.md`; K1 confirms where the toolchain supports it (macOS, and Linux if it runs there).
- **Data files** (the design configuration, the product file, corpora formats): a change that makes a valid file invalid or changes its meaning takes a new `format` version and a fixture proving the old file still reads. A consumer's file never breaks on a bump.
- **Corpus outcomes.** A changed expected outcome is Breaking for every consumer, because their tests read it.
- **Prepared together.** A breaking Keel pull request describes the consumer changes that will adopt it. Those are prepared beside it and opened once the Keel tag exists, never against an unmerged Keel branch.

## 5. Quality

### 5.1 Tests per package

- Swift Testing (`import Testing`), one test target per product: `Tests/<Product>Tests/`. Every public symbol and every code path is tested in the pull request that adds it.
- Offline, deterministic and fast: no network, no wall clock, no real home folder, no sleeps. Time comes from an injected clock; files only under a unique temporary folder; homes, file systems and process starts are injected.
- Ported test cases come over with their code: a port is done when the origin's cases for that piece pass in Swift, or the pull request lists each dropped case and why it does not apply.

### 5.2 CI and the check loop

- `make check` runs, cheapest first: conventions (product names, consumer identifiers, domain words, emoji, the `SAFETY:` comments on unsafe code, single homes), format check, lint and build with warnings as errors, tests, the tooling's script tests, and the API-break check.
- **Linux CI** runs `make check` on every pull request: the pure products (`KeelFixtures`, `KeelYAML`, `KeelJSONSchema`, `KeelMCP`, `KeelSettings`, `KeelText`, `KeelAgentHosts`, `KeelFiles`, `KeelDesignConfig`) build and test there. Darwin products sit behind `#if canImport(Darwin)` so the package resolves on Linux.
- **macOS CI** runs `make check` and the snapshot render on release tags and by hand.
- **macOS-only suites are opt-in:** suites named `MacOS…` (a real FSEvents stream, the hotkey registration with no app on screen, verification of real signed test bundles) run only with `KEEL_MACOS_TESTS=1` through `make test-macos`. No test registers a login item, launches an app or opens a window.
- Size budgets per product in `scripts/budgets.tsv`; `make size` reports them.

### 5.3 Snapshot tests and shared conformance suites

- **Design snapshots.** `make snapshots` draws every component of §3.4 offscreen with `KeelSnapshots`, in light and dark, solid and glass, with Reduce Transparency and Increase Contrast, and the menu panel as an app lays it, its tint alone. Images are evidence for review, compared with the canvas; the resolved-configuration tests are the exact, golden checks.
- **Conformance suites consumers run.** Each is a corpus in `spec/` plus a runner entry in `KeelFixtures`; a consumer runs it against its own code under its own profile or product parameters:

| Suite | A consumer proves |
|---|---|
| YAML profile | Its parser accepts and refuses exactly what its profile says |
| JSON-RPC | Its MCP server (built on `KeelMCP` or not) answers every transcript of each era it claims |
| JSON Schema | Its validator reports each failure at the expected pointer |
| Agent hosts | Its Connect and Disconnect give the expected bytes and backups for every catalogued host, with its own product name in place of the corpus's placeholder |
| Design configuration | Its override file validates and resolves as expected over Keel's default |
| Update scripts | Its product file and hooks pass the scripts' tests: an unsigned tag, an unknown signer, an older tag under a newer name, a hash mismatch and a bundle of another team are refused |

A consumer with a Rust core runs the YAML, JSON-RPC, JSON Schema and host suites from vendored copies when it adopts them (§7.1).

## 6. Delivery plan

### 6.1 Working rules

- **Process** follows Keel's `AGENTS.md` and `docs/agent-guide.md`: topic branches, merge commits, never a squash, `make check` before every push, one ticket per pull request with its tests and rule updates. The first commit, the skeleton, is the one change made on `main`, by the owner or an agent the owner asks.
- **Dependencies are explicit.** A ticket starts when every ticket in its "Depends on" column is merged. A consumer trial in that column (a spike run in a consumer's repository) counts once its result is recorded as a Keel decision record.
- **Gates** (the owner's explicit sign-off before merge): **Plan** (this file), **Rules** (the non-negotiables, the gates, the convention caps), **Public API** (any public symbol, schema, data-file format or corpus outcome), **Design** (default configuration values, components' look), **Distribution** (`KeelUpdater`, the login item in `KeelMacEdge`, `tooling/release`, `tooling/update`), **Decisions** (every new record).
- **Independent review** by a separate agent session reading only the diff and the rules: K6 (YAML reader), K8 (atomic write), K12 and K13 (MCP), K18 (editing hosts' configs), K20 and K21 (the updater).
- **Consumer described, never named.** Every ticket's pull request describes the consumer change that uses it in generic words (§0.2 rule 3). Keel ticket IDs appear only in this plan and in pull request bodies; consumer ticket, spike and decision identifiers appear nowhere in this repository or its pull requests. The mapping from Keel tickets to consumer tickets lives in each consumer's own plan.
- **Ticket tables** have the columns `ID | Ticket | Depends on | Gate | Needed by | Done when`. "Needed by" is the first consumer need that waits for it, in generic words; "Done when" is checkable.

### 6.2 Tickets

**Foundations** (while the first consumer writes its contracts)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K0 | (owner) Repository skeleton at `~/Code/keel` with the agent setup: no `Package.swift` until the first package (the Swift steps of `make check` say so and pass), `AGENTS.md` and the `CLAUDE.md` symlink, `docs/agent-guide.md`, `Makefile` with `check`, `conventions`, `fmt`, `lint`, `test`, the hooks, Linux CI on pull requests and macOS CI on tags and by hand, the pull request template, `LICENSE` (Apache-2.0) and `NOTICE`, `README.md`, `CHANGELOG.md`, `spec/README.md`, `spec/decisions/README.md` with the founding record; the public GitHub repository under the owner's account, created when this first pull request is ready | - | Rules, Decisions | Everything | `make check` passes on the empty skeleton locally and in Linux CI; the hook refuses a commit on `main`; the repository is public and holds nothing private: no consumer name, consumer identifier or private plan |
| K1 | Conventions: domain-word refusal over `Sources/`, `tooling/` and `spec/` (the word lists come from each consumer's list, vendored), emoji, `SAFETY:` comments, the API-break check, `scripts/budgets.tsv` from §2.1 with `make size` | K0 | Rules | All packages | Each check fails on a planted violation in its own test |
| K2 | Decision records beyond the founding record: the package set; exact pins; no consumer, no code; corpora as the single home of contracts; `KeelMCP` waiting on the MCP SDK decision | K0 | Decisions | K3 onward | Every record has an index row; no record names a consumer |
| K3 | Spec conventions and schemas (`spec/conventions/`): fixtures, diagnostics, settings catalogue entries, tool surface, error registry, crash points | K0 | Public API | The first consumer's contracts: format, dashboards, tool surface, settings and store | Each schema has valid and invalid samples that the conventions check validates; the first consumer's drafts of those contracts validate against them |
| K4 | `KeelFixtures` with the conformance-suite runner | K1 K3 | Public API | The first consumer's fixture loader; its parser | The origin's fixture-loader cases pass; an empty or missing manifest fails; a sample manifest runs as parameterised tests on Linux |
| K5 | YAML rule table, profiles and corpus (`spec/yaml/`), with one profile from the first consumer's YAML subset and one from the Rust-core consumer's parser behaviour | K3 | Public API | The first consumer's format contract, signed off with it | Every rule has valid and invalid cases under each profile; the corpus loads with `KeelFixtures`; each profile is named by what it allows, never by a product |
| K6 | `KeelYAML` with profiles | K4 K5 | Public API | The first consumer's parser | The whole corpus passes under each profile on Linux; spans point at the offending bytes; independent review has no high finding |
| K7 | Repository tooling: `tooling/repo`, `tooling/public`, `tooling/sync.sh`, the product file's repository keys, merged from the founding consumers' scripts with the newer export | K1 | Rules | The first consumer's switch to vendored scripts; its public mirror | The first consumer's current `make public-check` output is reproduced byte for byte by the vendored copy in a disposable clone; a modified vendored file fails the hash check; the branch flow is a parameter |
| K23 | The shared file-over-app rule: its text in `tooling/repo/rules/file-over-app.md`, product-neutral, for a consumer's `AGENTS.md` to carry byte for byte; `spec/state-register/` (the schema and samples of the state register a product may keep: entries classed rebuildable, disposable or authoritative with their reason, alteration, loss, decision record and writers; edits of other programs' files; system registrations); the conventions runner's `state-register` verb (the register's shape, allowed classes, decision records in the index, writers, and a `state:` tag naming an entry on every call a consumer's patterns file names) and `rule-text` verb (the block between its marker lines, verbatim); the invariant-test pattern in `tooling/README.md` | K1 K3 K7 | Rules, Public API | A consumer's adoption of the vendored tooling, which carries the rule and its register from the start | Each verb refuses each planted violation in `scripts/tooling-test.sh` (an untagged call, a tag naming no entry, a tag outside its entry's writers, a class not allowed, a record missing or without an index row, a block that differs by one byte); the tooling's reader agrees with the schema on every sample; the first consumer's register, written against the schema, passes `state-register` |

**Core packages** (beside the first consumer's engine work)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K8 | `KeelFiles`: atomic write, advisory lock, leftover sweep, crash-point hook | K4 | Public API | The first consumer's crash-safety spike and managed write | The origin's write cases pass; a crash injected at each registered point leaves the old file or the new one, never a partial one; two processes contending for the lock serialize; independent review has no high finding |
| K9 | `KeelWatch`: FSEvents stream, flag table, debounce, lost-event rescan, periodic stat check, wake hook | K8 | Public API | The first consumer's index and watcher | The flag-table and debounce cases pass with a stand-in stream; the `MacOS…` suite sees a write, a rename and a dropped-events rescan in a temporary folder |
| K10 | `KeelSettings`: catalogue model, combine rules, comment-preserving line edits | K4 K6 | Public API | The first consumer's settings | Every combine rule has cases; a write-back keeps every other byte, comments included, across the origin's write-back cases |
| K11 | `KeelJSONSchema` and `KeelText`, with `spec/jsonschema/` | K4 | Public API | The first consumer's schema operations and MCP server | Every validator case reports its pointer; bundled schemas have no `$defs` collision; the escaper's fixtures neutralise every control, format and bidirectional character; the diff stays within its bound |
| K12 | `KeelMCP` (1): `spec/jsonrpc/` and the transport: stdio loop, both eras, faults, `ping`, negotiation, call-before-initialize | K11, the MCP SDK decision (record 0008) | Public API | The first consumer's MCP server and CLI | Every transcript of both eras passes; EOF and a broken pipe exit 0; logs reach stderr only; startup within the first consumer's budget, stated in the pull request; independent review |
| K13 | `KeelMCP` (2): registry-driven `tools/list` with annotations and cursors, validation before dispatch, `structuredContent` mirroring, guidance assembly with caps | K12 | Public API | The first consumer's MCP tools and guidance | The tool and guidance transcripts pass with a test registry; an over-cap section fails its bound test; independent review |

**App packages** (ready before the first consumer's interface work)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K14 | Design configuration: `spec/design/` (README, `design.schema.json`, `default.json` from the canvas, examples, the layering corpus) and `KeelDesignConfig` | K2 K4 | Design, Public API | The first consumer's design gate (it checks Keel's default); its menu panel | Every default value is checked against the canvas role it comes from, and the first consumer's seeding record is complete; the layering corpus passes on Linux (one-colour override, whole-language override, unknown key, wrong type); the schema validates `default.json` |
| K15 | `KeelDesign` foundations and `KeelSnapshots`: theme from the resolved configuration, Inter, type, measures, text and layout primitives, tooltip, glyph grid and view | K14 | Design, Public API | The first consumer's menu panel, menu and charts | `make snapshots` draws every primitive and the glyph set in light and dark with no window on screen; registering an override changes the next render in a test |
| K16 | `KeelDesign` components: window chrome, rows, buttons, badges, segmented switch, menu panel with the glass rule and its solid fallback | K15 | Design, Public API | The first consumer's menu panel, menu and window shell | `make snapshots` draws each component in light and dark, solid and glass, with each accessibility fallback and with the macOS 15 path forced; the owner compares them with the canvas; no component holds a literal colour or measure |
| K24 | `KeelDesign` glass and motion: the menu panel's tint over the host's material, Increase Contrast's thicker tint, the `motion` group and the motion system (record 0009) | K16 | Design, Public API, Decisions | The first consumer's menu panel; the second founding consumer's menu, on its move to Keel | Every animation in `KeelDesign` names a motion token, which a test enforces; the switch's two edges settle within half a point by 0.45 s on a stand-in ticker; Reduce Motion falls back to fades; `make snapshots` draws the panel over the backdrop and as an app lays it |
| K17 | `KeelMacEdge`: hotkey, login item rules, installed-copy placement, move to Applications | K4 | Distribution, Public API | The first consumer's global hotkey, login item and setup | With stand-ins for `SMAppService` and the hotkey API: a refused registration is never repeated, a login item the person switched off is never re-enabled, a build-folder copy never registers; the origin's placement cases pass |
| K25 | `KeelMacEdge` window management and `spec/windows/`: the follower, placement, activation and re-keying, the dialog lift, the keyboard hand-off, refitting (record 0010) | K17 | Public API, Plan, Decisions | The second founding consumer's windows, on its move to Keel; the first consumer's windows | With stand-in windows and deferred windows that never reach the screen: every placement case (bound, margin, cascade, second and small screens, the opening screen) passes; a raise re-keys once the activation completes; a window lifted for a dialog goes back to its level after the last answer; the next window takes the keyboard; a content size change is fitted once at the next turn; only an open on-screen window resizes on the system's animation |
| K18 | `KeelAgentHosts` and `spec/hosts/`: the catalogue, detection, add and remove by direct edit with backup and parse check, moved-path rewrite | K4, the host walk (§8.2) | Public API | The first consumer's Connect | Every catalogued host's fixtures pass in a disposable home: add, add again (idempotent), remove restoring the bytes, moved path; a file that would not parse after the edit is left untouched; the host walk's finding on whether Claude Code keeps the edit is recorded in `clients.md`; independent review |

**Charts** (before the first consumer's dashboards)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K26 | `KeelCharts` (1) and `spec/design/README.md` section 18: goal track and ring with a pace tick and an "at most" fill, bars with gap slots, stubs, open buckets and goal lines, a line with raw dots, a trend broken or dotted at gaps and a goal band, a calendar grid of day states, a metric tile with a delta, legends; `trendUp` and `trendDown` glyphs (record 0011) | K16 K24 | Public API, Design, Plan, Decisions | The first consumer's dashboards and menu tiles | Tests prove a gap is never drawn or said as a zero, an open bucket is said as so far, the app's summary sentence reaches the chart descriptor, and no chart names a colour or a motion of its own; `make snapshots` draws every chart in every state in light and dark, which the owner compares with the canvas |
| K27 | `KeelCharts` (2): stacked bars by category, a week strip of trackers by day and one tracker's week as a row of days, a streak badge, streak tiles and every run on a track, a consistency tile, horizontal bar rows on a shared scale, a range bar per bucket and a dot strip with its usual window | K26 | Public API, Design, Plan | The first consumer's dashboards | Each part keeps K26's rules for gaps, open periods, shapes and the summary sentence, under tests; `make snapshots` draws each in every state in light and dark |
| K28 | `KeelCharts` (3): grouped bars a series side by side with the app's words under each label, count circles with a zero as a ring, a segment meter on a short scale, dot rows on a shared axis such as a time of day, and pale bars under a line on their own axis or another's | K27 | Public API, Design, Plan | The first consumer's dashboards and menu tiles | Each part keeps K26's rules for gaps, open periods, shapes and the summary sentence, under tests; `make snapshots` draws each in every state in light and dark |

**Chart system** (the charts the canvas redrew; 0.4.0 holds K29, 0.5.0 holds K30 to K37, §4.1)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K29 | Hue families and solid steps in `KeelDesignConfig` and `spec/design/`: `DataHue` gains `blue`, `indigo`, `fuchsia`, `cyan` and `green`; `amber`, `orange` and `slate` are deprecated, still read and left out of `data.hue-order`; `default.json` takes the canvas's ten families in light and dark, violet apart from the accent; `data.step-levels` (16, 28, 48, 60, 68 and 84 percent) and each hue's solid steps (`DataStep`, `DataTokens.step`), derived by blending the hue over `color.surface` in each appearance; `data.over`, the fill of a part over a limit, apart from `color.warn`, which is a text tone; `spec/design/README.md` sections 5, 7.2, 12 and 18 | K14 K28 | Design, Public API | The first consumer's data colours and the solid steps of its charts | Each derived step equals the canvas's step token in light and dark; every family keeps 3:1 against the card at full strength and 2:1 at the 60 step in each appearance, under tests; no default hue equals the accent; an override file written for 0.3 still validates and resolves the same, under the layering corpus; `CHANGELOG.md` has a Breaking entry for the new cases with what a consumer changes |
| K30 | `KeelCharts` steps foundation: the heat ramp's steps give way to K29's named solid steps in every chart; the no-entry slot (dashed, the plot's full height, its top corners rounded), the baseline under bars, a second line under an axis label for the app's detail words (`KeelChartBucket.detail`), the over-limit swatch and solid swatches in the legend; axis and tick labels in one file, and one test sheet for each chart family | K28 K29 | Public API, Design | K31 to K37; the first consumer's charts on the new steps | No chart draws a data mark with opacity, which a source test enforces; a gap is drawn and said as no entry, never a zero; the detail words reach the chart descriptor; `make snapshots` draws every chart in light and dark |
| K31 | `KeelCharts` bars on the chart rules: past buckets at the 60 step and today in the full hue with no outline; top corners rounded only; the bar gap by the number of slots; bars on the baseline; a goal band on the 16 step; under an "at most" goal the hue up to the limit, a 1 point gap, then the part over in `data.over`, past buckets too; the app's "so far" words under today's label | K30 | Public API, Design | The first consumer's bar charts | Tests prove an "at least" goal no longer lightens the bars under it, a bar over its limit splits at the limit in every hue and both appearances, a gap stays a slot and a zero a stub; `make snapshots` draws each state in light and dark, which the owner compares with the canvas |
| K32 | `KeelCharts` goal tracks and rings: one pace tick, a 1.5 point ink line on every track and ring, at the end on the last day; goal and limit ticks dashed in `data.goal`; past an "at most" limit a 1 point gap, then `data.over`; a ring's stroke as a parameter, for small rings; a second line under the value for the app's "so far" words | K30 | Public API, Design | The first consumer's progress bars, rings and menu tiles | Tests prove the pace tick is the same on tracks and rings, sits at the end on the last day, and that the over-limit part starts after the gap at the limit in every hue; `make snapshots` draws each state in light and dark |
| K33 | `KeelCharts` lines and the two-panel measure pair: 2 point lines broken at a gap with its slot; three grid lines inset from top and bottom with the ticks in their own column; raw points and readings at the 60 step and the latest point in full on a surface halo inside the plot; `KeelMeasurePair`, two measures on two stacked panels sharing the buckets, each with its own scale, the app's panel label and the "at most" split; `KeelChartOverlay.domain`, the line's own axis in `KeelBarLineChart`, deprecated | K30 | Public API, Design | The first consumer's line charts and charts of two measures | Tests prove no chart draws a second value axis, a line breaks at every gap in both panels, and the latest point's halo stays inside the plot; the deprecated axis still draws as before; `CHANGELOG.md` names the deprecation and its replacement; `make snapshots` draws each in light and dark |
| K34 | `KeelCharts` calendar and week: calendar cells on the 28, 48, 68, 84 and full steps by value, a logged zero (`KeelCalendarCell.State.zero`) on the empty fill, a dashed cell for no entry, today ringed in ink; `KeelWeekStrip` and `KeelDayRow` with past days at the 60 step, today in full, and an open today as a box in the hue | K30 | Public API, Design | The first consumer's calendars and week views | Tests prove a logged zero and no entry differ by shape and in the chart descriptor, and the cell's step follows its value; `make snapshots` draws each state in light and dark |
| K35 | `KeelCharts` counts, ranges and dots: count circles with the number in ink on the 60 step and in the surface colour on today's full circle, a dashed circle for no entry; range bars with past buckets at the 60 step; `KeelDotRows` with an optional cut-off, a dashed rule after which a dot takes `data.over`; the dot strip's usual window on the 16 step | K30 | Public API, Design | The first consumer's count, range and time-of-day charts | Tests prove every number keeps its contrast on its circle in each hue and appearance, and only a dot after the cut-off takes `data.over`; `make snapshots` draws each state in light and dark |
| K36 | `KeelCharts` stacks, groups, rows and the mix bar: stacked bars on the stacked ramp (full, 68 and 48) on every bucket, today named by its label; grouped bars with older periods at the 48 and 68 steps and the current one in full with the app's "so far" words, without a hatch; bar rows on `data.empty`; `KeelMixBar`, one bar of parts 2 points apart on the stacked ramp, each named under its part | K30 | Public API, Design | The first consumer's stacked, grouped and share charts | Tests prove the stacked ramp is the same on every bucket and in the mix bar, and an open group keeps every series apart; `CHANGELOG.md` says the hatch is gone; `make snapshots` draws each state in light and dark |
| K37 | `KeelCharts` chart card and tiles: `KeelChartCard`, the card every chart sits in: a header tile in the hue with the app's glyph, a title that wraps to a second line and is never cut, the meta and the caption in the app's words, padding, gaps, radius and edge from tokens, and the hidden, empty and invalid states; `KeelMetricTile`'s header on the same tile; `KeelStreakBadge` on a larger hue tile; the headers of `KeelStreakTile` and `KeelConsistencyTile` | K30 | Public API, Design | The first consumer's dashboard cards and menu tiles | Tests prove a long title wraps and keeps every word, every mark stays inside the padding, and each state reads the app's words; `make snapshots` draws the card in every state, full and half width, in light and dark |

K31 to K37 each change one family of charts and run in parallel once K30 is merged; each updates `spec/design/README.md` section 18 for its part, and the snapshots of every chart it touches are compared with the canvas. The canvas also draws chart forms Keel does not have. Each becomes a ticket here only when a consumer ticket is ready to draw it (§0.2 rule 3); until then none has a row.

**Release and update** (before the first consumer's release pipeline)

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K19 | `tooling/release` and the product file's release keys | K7, the release trial (§8.2) | Distribution | The first consumer's release pipeline | With stand-ins for `codesign`, `notarytool`, `stapler` and `git`, the script tests refuse an unnotarized build and a missing designated requirement; the tag names the zip's hash; no private key is in the repository |
| K20 | `tooling/update` and `spec/update/`: `auto-update.sh`, `update.sh` with its hooks, `install.sh`, `uninstall.sh` | K19 | Distribution | The first consumer's updater | The update suite of §5.3 passes; the flag and outcome-code contract in `spec/update/` covers every flag the origin's installed copies pass, so an app already in the field can adopt the scripts; until the scripts have carried an installed copy from one public release to the next, `CHANGELOG.md` marks them unproven in the field; independent review |
| K21 | `KeelUpdater`: schedule, cursor, outcome codes, skip after rollback, staged-bundle verification | K17 K20 | Distribution, Public API | The first consumer's updater | The origin's updater cases pass without its daemon; a bundle of another team, a changed designated requirement and a Gatekeeper refusal are each refused with their outcome code; independent review |

**1.0**

| ID | Ticket | Depends on | Gate | Needed by | Done when |
|---|---|---|---|---|---|
| K22 | Keel 1.0: public API review, deprecations removed, `CHANGELOG.md` and `README.md` complete | K0-K21, K23, the first consumer's 1.0 and the second founding consumer both released on Keel | Public API | Later apps' adoption | The owner reviews the API listing; the API-break check runs against 1.0 from then on |

### 6.3 What a consumer needs when

Each Keel ticket lands and is tagged before the consumer change that needs it starts. The first consumer's plan maps its own tickets to these, takes the moved code out of its budgets, and is changed in its own repository.

| Consumer stage | Keel tickets tagged before it | Why the consumer does not wait |
|---|---|---|
| Spec layout and fixture loader | K3; K4 | Its contracts load nothing yet; the loader's first real use is its parser |
| Contracts: format, dashboards, tool surface, settings, store | K3, K5 | Spec-only Keel tickets, landed while the consumer sets up its repository |
| Vendored tooling, with the file-over-app rule and its register | K7, K23 | Its rule file, register and patterns file are written while Keel's ticket is reviewed; nothing it writes yet keeps state outside its files |
| Design gate | K14 | The gate waits for the canvas review anyway |
| Spikes: agent hosts, the MCP SDK, the release pipeline | None; their results feed K18, K12 and K19 | Spikes prototype in the consumer; Keel builds the result |
| Parser stages up to YAML | K4, K6 | The parser waits for its format sign-off, which gives Keel that time |
| Managed write and its crash-safety spike | K8 | The managed write waits for the consumer's own writer |
| Index and watcher | K9 | Waits for the managed write and an index spike |
| Settings | K10 | Waits for the managed write |
| Operations, MCP server, guidance, CLI | K11, K12, K13 | Wait for its service layer and protected changes, late in its core work |
| Interface: menu panel, menu, charts, quick-log, window | K14, K15, K16, K17; K26, K27 and K28 for the charts | Wait for the design gate and the service layer |
| Data colours on the hue families | K29, in 0.4.0 | Its own colour names map to the families first, under its own gates |
| Charts on the redrawn chart system: cards, words, previews | K30 to K37, in 0.5.0 | It moves its colours on 0.4.0 while the restyle is built |
| Connect and setup | K17, K18 | Wait for the menu panel and the CLI |
| Release pipeline and public mirror | K7, K19 | Its release work comes last |
| Updater | K20, K21 | Waits for the release pipeline |

## 7. Later

### 7.1 A consumer with a Rust core

The second founding consumer, an app with a Rust core and a Swift shell, switches to Keel only once Keel is built and tested in the first consumer; it plans the switch in its own repository. Keel holds none of its tickets. The study's suggested order is input to that plan, not a commitment:

1. Tooling (`tooling/repo` with its `dev` branch flow, `tooling/public`), proven by `make public-check` giving the same tree.
2. Conformance corpora in its Rust tests, outside its `spec/`, so no contract changes.
3. `KeelDesign` and `KeelSnapshots` in its Swift shell (Swift 5 language mode, macOS 15 floor; a Swift 6 package links into it), proven by its snapshot images before and after, behind its design gate.
4. Release, update and install scripts last, under its security gate, only after the first consumer's release walk and its own first field update, keeping every flag and outcome code its installed copies use.

Its Rust implementations of the YAML subset, the MCP server, the host editor and the updater stay in it. Moving any into a Rust crate in Keel is a later decision for that consumer.

### 7.2 More packages and tooling

Each needs a consumer change before it is built (§0.2 rule 3):
- `templates/new-app/`: a new product's skeleton (rules, `Makefile`, `Package.swift` with Keel, `spec/README.md`, CI, budgets), when the next Swift Mac app starts.
- Eval transcript, drive and report tooling, ported from an existing Rust implementation, when a second product has an agent eval.
- A shared crash-report or diagnostics package, widgets or App Intents helpers, an iOS floor: only when a consumer's plan asks.

### 7.3 Rust crates

None until a Rust consumer asks for one. A Rust consumer's own implementations stay in it.

## 8. Decisions and open questions

### 8.1 Founding decisions

Decision record 0001 states them in Keel's own words; later records refine or supersede it.

| Decision | Where it lands |
|---|---|
| Generic building blocks only: no consumer name, identifier or domain | §0.2 rule 1, `AGENTS.md` non-negotiable 2 |
| Each consumer keeps its own core, in its own language; Keel holds what they share; Swift is the default core for Mac-first products | §0.1, §1.1, §7.3 |
| Every generic Swift utility lives in Keel from the start, never incubated in a consumer | §2.1 |
| The design system is fully data-driven and layered: one default configuration, an app's file overriding it value by value, plain JSON with a published schema | §3 |
| Solid design everywhere with the cooler blue-grey dark palette; glass only on the menu bar panel and its segmented switch, with solid fallbacks | §3.3, §3.4 |
| Public from the start under Apache-2.0, with a `NOTICE` file | K0, §4.2 |
| macOS 15 floor; macOS 26 pieces say so and fall back | §0.2 rule 6, §2.1 |
| 0.x versioning: a breaking change bumps the minor with migration notes; 1.0 once both founding consumers ship on Keel, the first in its own 1.0 | §0.2 rule 5, §4 |
| Agent-host Connect edits each host's configuration file directly, with a backup and a parse check | `KeelAgentHosts`, K18 |
| The signed-tag updater (`git ls-remote`, SSH-signed tags, hash checks, Developer ID requirement and Gatekeeper), not an update feed | `KeelUpdater`, `tooling/update` |

### 8.2 Open questions

1. **`KeelMCP` or the official MCP Swift SDK.** Closed by record 0008 ([`spec/decisions/0008-mcp-hand-rolled.md`](spec/decisions/0008-mcp-hand-rolled.md)): the comparison in the first consumer kept the default. `KeelMCP` is hand-rolled with no third-party dependency, and the SDK is only a test client, from a package outside Keel's own.
2. **The host walk.** Whether Claude Code keeps a direct edit of its configuration file is confirmed by the owner's host walk in the first consumer; its finding is recorded in `spec/hosts/clients.md` and a decision record before K18.
3. **The release trial.** Developer ID signing, notarization and a signed tag served from a disposable repository are tried in the first consumer; the result becomes a decision record before K19.
4. **Packaging the corpora for SwiftPM.** Closed by record 0007 ([`spec/decisions/0007-corpora-from-the-checkout.md`](spec/decisions/0007-corpora-from-the-checkout.md)): `KeelFixtures` reads `spec/` from the pinned checkout, found from its own source location, and copies nothing.
5. **Cursor and other hosts in Connect.** Connect edits "the matching files for other hosts", while a consumer may give Cursor a copyable snippet instead. Cursor's global config file enters the catalogue only once a walk records its path and behaviour; whether a consumer's Connect then edits it is that consumer's choice.
6. **macOS CI on pull requests.** Keel is public, so its Actions minutes do not draw on private repositories' quota. Running the macOS job on every pull request that touches a Darwin product would catch more before merge. **Recommendation:** yes, if the owner agrees; it is a change to the check loop.
7. **A health check without a helper.** A consumer with no helper process has no ready answer that proves a new version works; it designs its own health-check hook before K20's tests can include it.

Closed: which key signs Keel's tags. The owner's existing SSH signing key, not a key of Keel's own (§4.1).
