# State register

A product that adopts the shared file-over-app rule (`tooling/repo/rules/file-over-app.md`) may keep
one state register: every piece of state it holds outside the person's files, every file of another
program it changes, and everything it registers with the operating system, each with the decision
record that chose it. Its shape is [`state-register.schema.json`](state-register.schema.json),
format version 1; what each member means is in the schema's descriptions. The conventions runner's
`state-register` verb checks a register and the code it covers (`tooling/README.md`). The register is
optional: a product without one is not out of compliance, and its rule file's `state-register none`
line says so.

| File | What it is |
|---|---|
| [`state-register.schema.json`](state-register.schema.json) | The register's schema |
| `fixtures/state-register.json` | Schema samples, valid and invalid, which `make conventions` validates and the tooling's tests run through the runner's reader |

## What the schema leaves to the check

- **Names** are unique across `entries`, `elsewhere` and `system`: a call-site tag names exactly one.
- **Classes.** Every entry's `class` is one of `allowedClasses`. A product allows only the classes it
  uses; allowing another is a change to the shared rule, signed off as one.
- **Places.** Every `where` starts at a place `places` declares, so no absolute path, and no path of
  the machine the register was written on, appears in it.
- **Records.** Every `record` is a decision record in the product's decisions folder,
  `<folder>/NNNN-<title>.md`, with a row in that folder's `README.md` index. `spec`, when given,
  exists.
- **Writers.** Every pattern in `writers` matches a file of the repository. A call-site tag in the
  covered code, `state: <name>` in a comment on the line that creates the state or alone on the line
  above it, names an entry whose `writers` match the tagged file. A line that matches one of the
  product's patterns for APIs that create persistent state carries such a tag.

## What a check cannot see

A framework can keep state for the app with no call in the product's code, such as window frames in
the app's defaults domain, and a plain file write looks the same whether it targets the person's files
or the product's own. The product's invariant test catches what the check cannot: it inventories what
a run left outside the person's files and fails on anything the register does not list
(`tooling/README.md`, The invariant test).

## Versioning

A change that makes a valid register invalid, or changes what one means, raises `formatVersion`
(`spec/README.md`, versioning).
