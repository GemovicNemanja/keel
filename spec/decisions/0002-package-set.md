# 0002 The package set

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions

## Context

Keel is seeded from a reuse study of the founding consumers' code, which listed the pieces they share and the pieces that stay in each product. Before any package is written, tickets and consumers need a fixed answer to three questions: how Keel is packaged, which products it holds, and where the line between a product and a consumer's own code runs. The product list itself, with each product's origin, dependencies, platforms, first need and size, lives in `PLAN.md` §2.1; this record says why it has that shape.

## Options

1. **One repository per package.** Each package versions on its own. A change that spans two packages needs two releases and two pins, a consumer pins a dozen versions that must agree, and every repository carries its own rules, CI and tooling.
2. **One SwiftPM package with one product.** A consumer imports everything: a command-line tool links SwiftUI and AppKit, the Linux build of the pure parts is impossible, and every consumer compiles code it never calls.
3. **One SwiftPM package at the repository root with one library product per target.** One version, one tag and one pin for everything Keel holds; a consumer names the products it imports and builds only those.

## Decision

Option 3. Keel is one SwiftPM package at the repository root (tools version 6.0, Swift 6 language mode with strict concurrency, `platforms: [.macOS(.v15)]`) with one library product per target, named `Keel<Name>`. The products are the fourteen of `PLAN.md` §2.1, and no others.

The study's pieces are cut along three lines:

- **By platform.** A product either builds on Linux and imports Foundation and nothing Darwin-only, or is marked Darwin and sits behind `#if canImport(Darwin)` so the package still resolves on Linux. A piece with a pure part and a Darwin part is two products: file watching (`KeelWatch`, FSEvents) is apart from the atomic writer (`KeelFiles`), and the design configuration (`KeelDesignConfig`, plain data and layering) is apart from the SwiftUI design system (`KeelDesign`). The pure half is then tested on Linux and read by code that draws nothing.
- **By what reads the data.** A catalogue that any language reads is a data file in `spec/` with one Swift product that reads it: the agent-host catalogue and the code that edits host configurations are one product, `KeelAgentHosts`.
- **By what stays in each product.** What the study marked as a pattern rather than a shared piece stays in each consumer: its own file encoding and frontmatter split, span edits, revision digests, scanning and reconcile, settings scopes and broken-file rules, protected-settings judging, requests, identifiers, its app core, window raising rules and its menu bar host. Keel offers the hook such code plugs into, never the code.

Keel's products depend only on each other and on the platform: no third-party dependency, so a consumer inherits none. The one possible exception is the official MCP Swift SDK, which record 0006 leaves to its own decision.

A product is added, split, merged or removed only with a decision record, a `PLAN.md` row and the Public API gate; record 0004 says when one may be added at all.

## Why

- A single version keeps the products that change together released together, and a consumer reviews one bump instead of reconciling many.
- One product per target keeps each consumer's build and binary to what it imports, lets a command-line tool skip the interface products, and lets Linux CI build and test every pure product.
- Splitting along the platform line, not along the study's folders, keeps every piece that can be tested on values testable on Linux.
- Leaving the patterns in each product keeps Keel generic: those pieces encode one product's model, and a shared version would have to know its callers.

## Consequences

- `Package.swift` declares one library product per target and the macOS floor; `make conventions` checks the floor and that every product has its own `AGENTS.md` and test target.
- Each product arrives with the ticket that builds it, never before (record 0004).
- `README.md`'s package table and `PLAN.md` §2.1 list the same products; a change to the set updates both.
