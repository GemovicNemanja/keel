# Changelog

Every change a consumer sees, newest first, one section per release tag (`AGENTS.md` §9). Each
section lists `### Added`, `### Changed`, `### Breaking` and `### Fixed`; every Breaking entry says what a
consumer changes, and `make check` refuses a public API break that Unreleased has no Breaking entry for.
While Keel is 0.x, a Breaking entry comes with a new minor version (`README.md`, Versioning).

## Unreleased

No release has been tagged.

### Added

- `spec/conventions/`: the JSON Schemas a consumer's contracts share, for fixture manifests, diagnostics
  and their code registry, settings catalogue entries, MCP tool surfaces, error registries and crash
  points, each with valid and invalid samples that `make conventions` validates.
- `spec/yaml/`: the strict YAML subset as a contract any reader implements: the rules every profile
  shares, a closed set of error kinds with their spans, ten switches a profile sets, the profiles
  `one-line-with-dates` and `multi-line-with-null`, and a corpus of valid and invalid cases with
  each outcome per profile, with JSON Schemas for profiles and corpus manifests.
