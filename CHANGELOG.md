# Changelog

Every change a consumer sees, newest first, one section per release tag (`AGENTS.md` §9). Each
section lists `### Added`, `### Changed`, `### Breaking` and `### Fixed`; every Breaking entry says what a
consumer changes, and `make check` refuses a public API break that Unreleased has no Breaking entry for.
While Keel is 0.x, a Breaking entry comes with a new minor version (`README.md`, Versioning).

## Unreleased

No release has been tagged.

### Added

- `tooling/`: the scripts a repository vendors with `tooling/sync.sh <version>` into `scripts/keel/`, with a
  `SHA256SUMS` its checks verify: the conventions runner over a per-repository rule file, the git hooks,
  `gh.sh`, `merge-pr.sh`, `size.sh` and the pull request and workflow templates (`tooling/repo/`), and the
  public mirror's export, check and publish (`tooling/public/`). Every value that differs per repository,
  the branch flow included, comes from the repository's product file.
- `spec/update/product.schema.json`: the product file, `<name>.keel.json`, format version 1, with its
  repository and public keys and schema samples.
- `spec/conventions/`: the JSON Schemas a consumer's contracts share, for fixture manifests, diagnostics
  and their code registry, settings catalogue entries, MCP tool surfaces, error registries and crash
  points, each with valid and invalid samples that `make conventions` validates.
