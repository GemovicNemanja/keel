# Tooling

The scripts a repository vendors from Keel: its conventions runner, git hooks and pull request
helpers, and its public mirror's export, check and publish. Every script reads the repository's
product file instead of a literal, so one copy serves every repository.

| Path | What it is |
|---|---|
| `sync.sh` | Vendors this folder at a release tag into a repository's `scripts/keel/`, or verifies a vendored copy |
| `product.sh` | Reads the product file: `check`, or `get <key>` |
| `lib/KeelTooling.pm` | The Perl the scripts share: the product file, path patterns, the rule file, the hash list |
| `repo/conventions.sh` | The conventions runner over the repository's rule file: files, commit subjects and messages, branches, pull requests |
| `repo/hooks/` | `pre-commit` (refuses a commit on the protected or integration branch, then runs `make check`) and `commit-msg` |
| `repo/gh.sh`, `repo/merge-pr.sh` | One `gh` command as the repository's account; a merge that follows the branch flow and needs every check |
| `repo/size.sh` | Line counts against a budgets file |
| `repo/templates/` | The pull request template and CI workflows a repository copies into `.github/` |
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
   and run `export.sh` and `check.sh` in `make check`.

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
