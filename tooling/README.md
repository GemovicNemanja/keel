# Tooling

The scripts a repository vendors from Keel: its conventions runner, git hooks and pull request
helpers, and its public mirror's export, check and publish, with the shared rule texts the runner
checks. Every script reads the repository's product file instead of a literal, so one copy serves
every repository.

| Path | What it is |
|---|---|
| `sync.sh` | Vendors this folder at a release tag into a repository's `scripts/keel/`, or verifies a vendored copy |
| `product.sh` | Reads the product file: `check`, or `get <key>` |
| `lib/KeelTooling.pm` | The Perl the scripts share: the product file, the state register, path patterns, the rule file, the hash list |
| `lib/hook-env.sh` | The shell the pre-commit hooks source: it drops git's variables for the commit in progress, and says why |
| `repo/conventions.sh` | The conventions runner over the repository's rule file: files, commit subjects and messages, branches, pull requests |
| `repo/hooks/` | `pre-commit` (refuses a commit on the protected or integration branch, then runs `make check` without git's variables for the commit in progress) and `commit-msg` |
| `repo/gh.sh`, `repo/merge-pr.sh` | One `gh` command as the repository's account; a merge that follows the branch flow, needs every check, and is authored with the repository's `git config --local user.email` |
| `repo/size.sh` | Line counts against a budgets file |
| `repo/templates/` | The pull request template and CI workflows a repository copies into `.github/` |
| `repo/rules/` | Shared rule texts a repository's `AGENTS.md` carries word for word: `file-over-app.md` |
| `public/export.sh`, `public/check.sh`, `public/publish.sh` | The public mirror's tree, the check that decides whether it may be published, and its commit on the mirror |
| `public/gitleaks.toml` | The secret scan's default configuration |

## Adopting

1. Write the product file, `<name>.keel.json` at the repository root, the only file with that
   ending there. Its keys and their defaults are in Keel's `spec/update/README.md`.
2. Vendor a release: `tooling/sync.sh <version> <root>` from a Keel clone, or
   `scripts/keel/sync.sh --from <keel clone> <version>` from the repository. The copy is never
   edited; a bump runs `sync.sh` again with the next version, in its own pull request.
3. Write the rule file the product file names, and point `make conventions` at
   `scripts/keel/repo/conventions.sh`. The runner refuses a vendored file whose hash differs from
   `scripts/keel/SHA256SUMS`, and `sync.sh --verify` checks the same on its own.
4. Point git at the hooks once per clone: `git config core.hooksPath scripts/keel/repo/hooks`.
5. Copy the templates from `scripts/keel/repo/templates/` into `.github/`, adding a repository's
   own sections and jobs. `promotion-guard.yml` is for a repository with an integration branch.
6. For a public mirror, write the manifest and the derived documents' heads the product file names,
   and run `export.sh` and `check.sh` in `make check`. `check.sh` decides only whether the tree may
   be published, not whether it builds: a manifest that leaves out a file the sources need passes
   it. So also build the exported tree with the repository's own build command, in CI or before
   each publish, for example `export.sh "$out" && swift build --package-path "$out"`.

Each script prints its usage in its header comment. They need git, Perl 5.14 or later with its
core modules, and, for `check.sh --secrets`, gitleaks.

## The rule file

One rule per line: a verb and its arguments, separated by spaces; an argument that starts with `'`
runs to the next `'` and keeps its spaces; `#` starts a comment. A path pattern is a path, a folder
ending in `/` (everything under it), `**/<name>` (a file of that name anywhere), or a glob where `*`
matches within one path part, `**` across parts and `?` one character. A list of patterns may end in
`!` and the patterns to leave out.

| Verb | Arguments | What it refuses |
|---|---|---|
| `types` | `<type>...` | A commit subject or branch whose type is not listed |
| `types-table` | `<file>` | The same, with the types read from the first column of the file's `` | `<type>` | `` rows |
| `ids` | `<pattern>` | The plan identifiers, a Perl pattern: refused in subjects, messages and branches, and in files by `refuse ids` |
| `require` | `<path>...` | A missing path |
| `require-in` | `<folder pattern> <name>` | A folder the pattern matches without `<name>` |
| `symlink` | `<name> <target>` | A `<target>` without a `<name>` symlink to it beside it, and a `<name>` that is not one |
| `cap` | `<lines> <pattern>...` | A matching file with more lines |
| `line-cap` | `<characters> <pattern>...` | A longer line in a matching file, outside code fences and table rows |
| `size-cap` | `<bytes> <pattern>...` | A larger matching file |
| `refuse` | `<check> <pattern>...` | In the matching files: `emoji`, `ids`, `home` (an absolute home path), `whitespace` (a carriage return or trailing whitespace), `conflict` (a merge conflict marker), `json` (invalid JSON), `links` (a relative Markdown link to nothing), `trap` (`fatalError` or `preconditionFailure`), `test-home` (a home folder in a test), `domain` (a domain word) |
| `safety` | `<pattern>...` | In the matching Swift files, unsafe code without a `// SAFETY:` comment directly above |
| `domain-words` | `<list> <allow list>` | The words `refuse domain` refuses: a file, or a folder of `.txt` files, one lowercase word a line; the allow list holds `<word> <path> <reason>` exceptions. In Markdown only table rows are checked |
| `single-home` | `<file> <pattern>...` | In the matching files, a fact the file's `<pattern><tab><home>` lines give one home, outside that home |
| `decisions` | `<folder>` | A record `NNNN-<title>.md` without a row in the folder's `README.md`, and a row without a record |
| `manifests` | `<folder>` | A fixture manifest `<folder><area>/fixtures/<name>.json` that the area's `README.md` does not name |
| `state-register` | `<register> <decisions folder> <patterns file> <code pattern>...`, or `none` | With `none`, nothing: it notes that the repository keeps no register. Otherwise a register its schema refuses, and what the schema cannot say (`spec/state-register/README.md`): a name used twice, a class outside `allowedClasses`, a `where` at an undeclared place, a `record` that is not a decision record with an index row, a `spec` that does not exist, a writer that matches no file. In the code the patterns select: a tag naming no entry, a tag in a file its entry's `writers` do not match, and a line matching a pattern of the patterns file without a tag |
| `rule-text` | `<file> <name>` | A `<file>` without exactly one block from `<!-- <name>: begin -->` to `<!-- <name>: end -->`, or whose block differs by any byte from `repo/rules/<name>.md` |
| `check` | `<script>` | Whatever the repository's own executable check refuses; it runs from the root with the file list, NUL-separated, on standard input |

Paths that differ only in case are refused everywhere. A verb the runner does not know is refused,
so a typo never switches a check off.

## The mirror's manifest

The product file's `public.manifest` lists, one per line, `exclude <path>` (a file, a folder ending
in `/`, or `**/<name>`) and `derive <out> <source> <mentions> <section>...`: `<out>` holds the
numbered `##` sections of `<source>` listed, in order and with their numbers kept, after
`<heads>/<out>.head`. With `<mentions>` `every`, every mention of `<source>` becomes one of `<out>`;
with `cited`, only a citation of a section does. A line holding `public-mirror: begin private`
starts a block that ends with the next line holding `public-mirror: end private`; the export drops
both lines and everything between them, in any text file, whatever comment marks them.

The public tree holds no symbolic links. The export writes a link as a regular file holding what the
exported tree holds at its target, with the target's mode: its private blocks removed, its citations
rewritten, and the overlay's file when the overlay replaces the target. A derived document or the
overlay's own file at the link's path still wins. So a source that links to a file elsewhere in the
repository, such as a package that embeds a spec file, exports a tree that builds. The export
follows a chain of links one step at a time and refuses the export when a step is an absolute path,
leaves the repository, or lands on an excluded path, a folder, a path the source tree does not hold
or a link already passed. A link the manifest excludes is left out without being followed.

## Shared rules

A rule several products hold word for word lives once, in `repo/rules/<name>.md`: its block, from
the `<!-- <name>: begin -->` line to the `<!-- <name>: end -->` line. A repository pastes the block
into its `AGENTS.md` and adds `rule-text AGENTS.md <name>` to its rule file, which then refuses any
difference. A Keel release that changes a rule's text fails each repository's check until it copies
the new block, in the pull request that vendors the release, under that repository's own gates.

`file-over-app` is the rule that the person's files are complete without the app. A state register
(`spec/state-register/`) is optional: a product without one writes `state-register none` in its rule
file, which passes and says so in the output. A product that keeps one adds a `state-register` line
naming it, with three inputs it supplies: its decisions folder, a patterns file, and the code to
scan, and the line enforces all of it. The patterns file holds one Perl regular expression a line,
`#` starting a comment line, each matching a call that creates persistent state in one of the
product's languages: a preferences store, a database open, a keychain item, a support or caches
folder, a shared container. Each such call carries a tag in a comment, `// state: <name>` (or after
`#`, `--`, `/*` or `<!--`), on its own line or alone on the line above. Any comment that starts with
`state:` is read as a tag.

## The invariant test

The check sees only calls in the product's own code. Each product also writes one test, in its own
language and test style, over every piece of state it keeps outside the files. A product with a
register reads it in the test, so a new entry fails the test until it has a case.
It runs against a disposable folder of the person's files and disposable local state (a temporary
support folder, a stand-in for the keychain), never the real ones.

1. **Build a corpus.** Generate files of every kind the format has, run the product to steady state,
   and record what a person can observe: every value, every problem, every listing, and what may run
   or is held for the person.
2. **Inventory.** List everything the run left outside the person's files under the product's state
   roots (its support, caches and shared container folders, its defaults domain, the keychain items
   of its services in the stand-in, every file of another program it changed) and fail on anything
   the product has not classed (in its register, when it keeps one). This catches state added
   through an API no pattern names.
3. **Check every piece.** Starting from the recorded state, delete each piece; with a register, an
   entry without a case fails the test.
   - *rebuildable*: rebuild, then compare with the recorded observation; they are equal.
   - *disposable*: restart, then assert that no definition or value is lost, that nothing is looser
     (no new grant, nothing runs or applies that could not before), and that the loss is shown where
     the product says (a register entry's `onLoss`).
   - *authoritative*: delete it, and separately alter it where its alteration is detected; assert
     that the product fails closed or shows the loss, and that nothing runs or reads as a success.
4. **Files alone.** Copy only the person's files to fresh local state. Every definition and value
   reads as before, every trust decision is absent, and nothing is written into the copied files
   except what the format allows.
5. **Uninstall.** Run the product's uninstall and its most destructive cleanup against the
   disposable folder. Every person's file is byte-identical afterwards, and in another program's file
   only the entries the product added have changed (a register's `elsewhere` entry names them).
