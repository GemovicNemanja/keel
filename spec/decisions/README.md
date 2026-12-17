# Decision records

Each record explains one decision that shapes Keel's code or contracts: the context, the options weighed, what was chosen and why. A record is immutable once merged; a later record supersedes it and says so.

- **Name:** `NNNN-<short-title>.md`, numbered in order, lowercase and hyphenated.
- **Length:** at most 200 lines; point at the spec for detail.
- **Index:** every record has a row below, and every row has a record; `make conventions` checks both.
- **Gate:** every new record needs the owner's sign-off (`AGENTS.md` §7).

| Record | Decision | Status |
|---|---|---|
| [0001](0001-founding.md) | The founding choices: generic only, consumers keep their cores, a layered design configuration, Apache-2.0, the macOS 15 floor, 0.x versioning, direct agent-host edits, the signed-tag updater | Proposed |
