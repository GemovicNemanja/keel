.DEFAULT_GOAL := help
.PHONY: help setup conventions test-scripts check fmt fmt-check lint test test-macos api-break build size snapshots

help: ## Show the available targets
	@awk 'BEGIN {FS = ":.*?## "; printf "Usage: make <target>\n\nTargets:\n"} \
	/^[a-zA-Z_-]+:.*?## / {printf "  %-13s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# The Swift steps run only once Package.swift exists. Until then each says so and passes, so the
# repository checks run on their own.
HAS_PACKAGE = test -f Package.swift
NO_PACKAGE = echo "$@: skipped, the repository has no Package.swift"
SWIFT_DIRS = $(wildcard Sources Tests)

setup: ## Install the repository's git hooks (once per clone)
	git config core.hooksPath .githooks
	@echo "git hooks installed from .githooks"

conventions: ## Check rule files, caps, identifiers, product and domain words, budgets, links, schema samples, the floor
	scripts/conventions.sh

# The convention checks are tested against a throwaway git repository: each check gets a planted
# violation and must refuse it. The schema checker is tested on schemas and documents it writes. The
# tooling consumers vendor, and Keel's own merge script, are tested in throwaway repositories with
# stand-ins for gh and gitleaks.
test-scripts: ## Test the convention checks, the schema checker and the vendored tooling
	scripts/conventions-test.sh
	scripts/schema-check-test.sh
	scripts/tooling-test.sh

check: conventions fmt-check lint test api-break ## Run every check that Linux CI runs, cheapest first

fmt: ## Format the Swift sources in place
	@if $(HAS_PACKAGE); then swift format format --in-place --recursive $(SWIFT_DIRS) Package.swift; \
	else $(NO_PACKAGE); fi

fmt-check: ## Check the Swift formatting and the swift-format rules without changing files
	@if $(HAS_PACKAGE); then swift format lint --strict --recursive $(SWIFT_DIRS) Package.swift; \
	else $(NO_PACKAGE); fi

# Warnings are errors everywhere (AGENTS.md §5).
lint: ## Build every target with warnings as errors
	@if $(HAS_PACKAGE); then swift build --build-tests -Xswiftc -warnings-as-errors; else $(NO_PACKAGE); fi

# --force-resolved-versions turns a stale Package.resolved into an error instead of a silent rewrite.
# Parallel agents share one Mac (AGENTS.md §11), so each test run caps its workers.
TEST_WORKERS ?= 4
test: test-scripts ## Run the tests (TEST_WORKERS=<n> sets the parallel workers)
	@if $(HAS_PACKAGE); then swift test --parallel --num-workers $(TEST_WORKERS) --force-resolved-versions; \
	else $(NO_PACKAGE); fi

# Suites named MacOS... run real macOS services, such as FSEvents streams over a temporary folder, and
# skip themselves unless KEEL_MACOS_TESTS=1. Linux has none of them.
test-macos: ## Run the opt-in macOS suites (a Mac only)
	@if [ "$$(uname -s)" != Darwin ]; then echo "$@: skipped, the macOS suites need a Mac"; \
	elif $(HAS_PACKAGE); then KEEL_MACOS_TESTS=1 swift test --force-resolved-versions --filter MacOS; \
	else $(NO_PACKAGE); fi

# SwiftPM's diagnosis against the last release tag; a break passes only when CHANGELOG.md announces it.
api-break: ## Refuse a public API break since the last release tag that CHANGELOG.md doesn't announce
	@scripts/api-break.sh

build: ## Build the packages
	@if $(HAS_PACKAGE); then swift build --force-resolved-versions; else $(NO_PACKAGE); fi

size: ## Measure each product against scripts/budgets.tsv (DIFF=<ref> adds the growth)
	@scripts/size.sh $(DIFF)

# The design snapshots are evidence for review, never committed: each run draws them into a new
# folder under the temporary directory and prints where. They need macOS, which draws them.
snapshots: ## Draw every design primitive, component, glyph and chart, light and dark, into a temporary folder (macOS)
	@if [ "$$(uname)" != Darwin ]; then echo "snapshots: skipped, drawing needs macOS"; exit 0; fi; \
	tmp="$${TMPDIR:-/tmp}"; dir="$$(mktemp -d "$${tmp%/}/keel-snapshots.XXXXXX")"; \
	KEEL_SNAPSHOTS="$$dir" swift test --filter 'KeelDesignTests\.DesignInForce/Snapshots|KeelChartsTests\.ChartSnapshots' && \
	echo "snapshots: drew the images into $$dir (index.json and charts-index.json list them)"
