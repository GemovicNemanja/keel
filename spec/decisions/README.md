# Decision records

Each record explains one decision that shapes Keel's code or contracts: the context, the options weighed, what was chosen and why. A record is immutable once merged; a later record supersedes it and says so.

- **Name:** `NNNN-<short-title>.md`, numbered in order, lowercase and hyphenated.
- **Length:** at most 200 lines; point at the spec for detail.
- **Index:** every record has a row below, and every row has a record; `make conventions` checks both.
- **Gate:** every new record needs the owner's sign-off (`AGENTS.md` §7).

| Record | Decision | Status |
|---|---|---|
| [0001](0001-founding.md) | The founding choices: generic only, consumers keep their cores, a layered design configuration, Apache-2.0, the macOS 15 floor, 0.x versioning, direct agent-host edits, the signed-tag updater | Proposed |
| [0002](0002-package-set.md) | One SwiftPM package with one library product per target, cut along the platform line, with no third-party dependency; each product's own patterns stay in the consumer | Proposed |
| [0003](0003-exact-pins.md) | Consumers pin an exact signed tag for the products, the corpora and the vendored tooling, and every bump is a reviewed consumer change | Proposed |
| [0004](0004-no-consumer-no-code.md) | A package, symbol, parameter or key lands only with a consumer change ready to use it; nothing is built for later | Proposed |
| [0005](0005-corpora-single-home.md) | `spec/` holds every contract once, as plain-data corpora that Keel and every consumer run; a changed outcome is a breaking change | Proposed |
| [0006](0006-mcp-waits-on-sdk-decision.md) | `KeelMCP` waits for the recorded result of the MCP SDK comparison; hand-rolled by default, and validation, bundling and guidance stay in Keel either way | Proposed |
| [0007](0007-corpora-from-the-checkout.md) | Swift tests read the corpora from the pinned checkout's `spec/`, found from `KeelFixtures`' own source location; nothing is copied, and a consumer injects the folder when its build remaps source paths | Proposed |
| [0008](0008-mcp-hand-rolled.md) | The MCP SDK comparison's result: `KeelMCP` is hand-rolled with no third-party dependency, and the official MCP Swift SDK is only a test client, from a separate package | Proposed |
| [0009](0009-host-material-and-motion.md) | The menu panel lays its tint over the system's own panel material; Increase Contrast thickens it and makes only the switch solid; motion is design data, with five tokens and their Reduce Motion fallbacks | Proposed |
| [0010](0010-window-management.md) | Window management for a menu bar app moves into `KeelMacEdge`: one window per surface, placement, activation and re-keying, the dialog lift and the keyboard hand-off; window raising rules no longer stay in each product | Proposed |
| [0011](0011-charts-package.md) | Charts get their own Darwin product, `KeelCharts`, on Swift Charts and `KeelDesign`'s tokens, so an app that draws no chart never links Charts and the design system keeps its budget | Proposed |
