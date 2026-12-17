# Product file

The product file is the one `<name>.keel.json` at the root of a repository that vendors Keel's
tooling (`tooling/README.md`): the values the scripts read instead of a literal. Its shape is
[`product.schema.json`](product.schema.json), format version 1; the scripts refuse a file the schema
refuses, and a second product file at the root.

| File | What it is |
|---|---|
| [`product.schema.json`](product.schema.json) | The product file's schema, with what each key means |
| `fixtures/product.json` | Schema samples, valid and invalid, which `make conventions` validates and the tooling's tests run through the scripts' reader |

## Keys

| Key | Read by | Absent |
|---|---|---|
| `name` | `publish.sh`: the mirror commit's subject and the default trailer | Required |
| `repository.account` | `gh.sh`, and through it `merge-pr.sh` | Required |
| `repository.branches.protected` | `conventions.sh pr`, `merge-pr.sh`, `pre-commit`, `publish.sh` (the mirror's branch) | Required |
| `repository.branches.integration` | The same scripts: topic branches merge into it, and only it merges into the protected branch | Topic branches merge into the protected branch |
| `repository.rules` | `conventions.sh`; `check.sh` reads its `ids` line | Required |
| `public.manifest` | `export.sh`, `check.sh` | Required with `public` |
| `public.heads` | `export.sh`: the folder of each `<out>.head` | The manifest's folder |
| `public.overlay` | `export.sh`, `check.sh` | `public` |
| `public.mirror` | `publish.sh` | Required with `public` |
| `public.issues` | `export.sh`: `<issues>/<number>` becomes "issue `<number>` of the development repository" | Issue links stay |
| `public.otherRepositories` | `export.sh`: a citation `<Name>'s <source>` stays as it is | None |
| `public.unlinked` | `export.sh`: a Markdown link into one of these folders keeps only its text; `check.sh` lets a record keep one | None |
| `public.mentions` | `check.sh`: refused except under `allowedIn` | None |
| `public.words` | `check.sh`: refused in any case | None |
| `public.emailDomains` | `check.sh`, beside the reserved example domains and GitHub's no-reply addresses | None |
| `public.records` | `check.sh`: files there may cite a section the derived documents leave out | Every file is checked |
| `public.changelog` | `check.sh`: required, one `## <major>.<minor>.<patch> - <YYYY-MM-DD>` section per version, newest first, no bare `#<number>` | Not checked |
| `public.gitleaks` | `check.sh --secrets` | `tooling/public/gitleaks.toml` |
| `public.trailer` | `publish.sh`: every mirror commit carries `<trailer>: <version>` | `<name>-Release` |
| `public.author` | `publish.sh`: the mirror commit's author and committer | `publish.sh` refuses to run |

A change that makes a valid product file invalid, or changes what one means, raises
`formatVersion` (`spec/README.md`, versioning).
