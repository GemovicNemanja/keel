# Keel

Keel is a set of Swift packages, contracts and repository tooling for building Mac apps. It holds
the parts every such app needs and none of any one app's logic: an MCP server, a strict YAML
reader, atomic file writes, file watching, settings, agent-host configuration, a signed-tag
updater, a data-driven design system with charts drawn from it, and test support. Each package is
a generic building block: what one app needs differently is a parameter, a hook or a configuration
value.

Packages support macOS 15 and later. A piece that needs a newer macOS says so and falls back to a
macOS 15 path. Packages marked Linux also build and test on Linux.

This repository holds the packages built so far, the contracts they implement and the setup for
building the rest. [`PLAN.md`](PLAN.md) is the authority on what is built, in which order.

## Packages

The Since column names the release that first shipped each package; a package marked planned is
in [`PLAN.md`](PLAN.md) and in no release. What each release added is in
[`CHANGELOG.md`](CHANGELOG.md).

| Package | What it provides | Platforms | Since |
|---|---|---|---|
| `KeelFixtures` | Spec fixture manifests and the runner for shared conformance suites | macOS 15, Linux | 0.1.0 |
| `KeelYAML` | A strict YAML subset with byte spans and a per-app rule profile | macOS 15, Linux | 0.1.1 |
| `KeelJSONSchema` | A JSON Schema 2020-12 subset validator that reports the failing pointer, and a bundler that makes a schema self-contained | macOS 15, Linux | 0.1.0 |
| `KeelMCP` | A stdio MCP server: both protocol eras, registry-driven tools, argument validation, guidance | macOS 15, Linux | 0.1.1 |
| `KeelSettings` | A settings catalogue model, combine rules and comment-preserving write-back | macOS 15, Linux | 0.1.1 |
| `KeelText` | An inert-text escaper, a link-scheme allowlist and a bounded line diff | macOS 15, Linux | 0.1.0 |
| `KeelAgentHosts` | Agent-host detection and adding or removing a server entry in each host's configuration file, with a backup and a parse check | macOS 15, Linux | planned |
| `KeelFiles` | Atomic writes with fsync and verification, and a cross-process lock | macOS 15, Linux | 0.1.0 |
| `KeelWatch` | File watching over FSEvents with debounce, periodic checks and rescans | macOS 15 | 0.1.1 |
| `KeelUpdater` | The signed-tag updater: check schedule, staging, verification, outcome codes | macOS 15 | planned |
| `KeelMacEdge` | A global hotkey, the login item kept in step with a setting, the move to Applications, a menu bar app's windows (placement, activation and the keyboard), the launch, the interface's clock, the presence step and the drag-in helper panel | macOS 15 | 0.1.1 |
| `KeelDesignConfig` | The design configuration: its schema, the default file and per-app overrides; ten hue families with their solid steps and the over-limit fill (since 0.4.0) | macOS 15, Linux | 0.1.1 |
| `KeelDesign` | The SwiftUI design system drawn from the resolved configuration: tokens per appearance, type with a bundled face, text layout, tooltips, a glyph set, and the components: window chrome, rows, buttons, badges, a segmented switch and the menu panel with its glass rule (since 0.1.2); motion, the brand, the menu and the menu bar icon, window pages, menus, panels, tables, form controls, formatting, and code, diff and output views (since 0.2.0); glyphs for everyday subjects and trend arrows (since 0.3.0) | macOS 15 | 0.1.1 |
| `KeelCharts` | A tracked value's charts on Swift Charts, drawn from the resolved design: goal tracks and rings, bars and stacked bars, lines with a trend, grouped bars, bars under a line, range bars, dot strips and dot rows, calendar grids, week strips, count circles, segment meters, streaks, bar rows, metric and consistency tiles and legends, each read by VoiceOver through the app's summary sentence | macOS 15 | 0.3.0 |
| `KeelSnapshots` | Offscreen rendering of views for snapshot tests, a glass stage, motion frames and the images' index | macOS 15 | 0.1.1 |

Besides the packages, `spec/` holds the contracts and conformance corpora that apps in any
language can run, and `tooling/` the repository and public-mirror scripts apps vendor with
`tooling/sync.sh`, with the shared rule texts their checks hold them to. Since 0.1.1 they hold the
file-over-app rule (`tooling/repo/rules/file-over-app.md`), the schema of the state register a
product may keep ([`spec/state-register/`](spec/state-register/README.md)), and the conventions
runner's `rule-text` and `state-register` verbs that check both
([`tooling/README.md`](tooling/README.md)).

## How an app adopts Keel

1. Depend on the packages it uses at an exact version, and commit `Package.resolved`, so every
   bump is a reviewed change in the app. To pin the release tagged `v0.4.0`:

   ```swift
   dependencies: [
     .package(url: "https://github.com/GemovicNemanja/keel.git", exact: "0.4.0")
   ],
   ```

   Then add each product the app imports, such as `.product(name: "KeelYAML", package: "keel")`,
   to its targets. Never commit a dependency on a branch or a local path.
2. Keep the app's own floor at macOS 15 or later.
3. Use the design system's default look as it is, or register an override file in the same JSON
   format with `KeelDesign.register(configuration:)` at launch: every value the file sets takes
   effect, and every value it leaves out comes from Keel's default. Apply `keelDesign()` at the
   root of each scene. The format and its schema live in `spec/design/`.
4. Run the conformance suites from `spec/` in the app's own tests where it implements a contract
   itself: `KeelFixtures` reads them from the pinned Keel checkout (`SpecFolder.keel()`).
5. To bump, read the `CHANGELOG.md` sections in between and apply each Breaking entry's
   migration notes in the same change.

## Versioning

Keel's releases are signed tags `v<major>.<minor>.<patch>`. Keel stays at 0.x while its API
settles: a breaking change bumps the minor version and comes with migration notes in
`CHANGELOG.md`, and a new capability or a fix bumps the patch. Version 1.0 comes once both of the
apps Keel was founded for ship on it, the first in its own 1.0; from then on only a major version
breaks. Pin an exact version, so no bump reaches an app unreviewed.

## Working on Keel

| Path | What it is |
|---|---|
| [`PLAN.md`](PLAN.md) | What to build and why, with the delivery plan |
| [`AGENTS.md`](AGENTS.md) | The rules for every contributor, human or agent (`CLAUDE.md` links to it) |
| [`docs/agent-guide.md`](docs/agent-guide.md) | How to work a ticket from start to merge |
| [`CHANGELOG.md`](CHANGELOG.md) | Every change an app sees, by version |
| `Makefile` | Every command; `make help` lists them |

Run `make setup` once after cloning, and `make check` before every push.

Keel never names the apps that use it. `make check` refuses their names, which it reads from a
private list kept outside the repository: the file `KEEL_PRODUCT_NAMES_FILE` names, by default
`~/.config/keel/product-names`, and in CI a repository secret. On a Mac without that list,
`make check` fails and says how to create it. A contributor without the list sets
`CI=true` for `make check` and the commit hooks, as CI runs a pull request from a fork: the
product-name check says it was skipped and passes, every other check runs, and the maintainer's
CI run covers it before merge. The rules are in [`AGENTS.md`](AGENTS.md), non-negotiable 2.

Keel is licensed under the Apache License, Version 2.0 ([`LICENSE`](LICENSE), [`NOTICE`](NOTICE)).
