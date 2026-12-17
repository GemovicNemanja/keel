// swift-tools-version: 6.0
import PackageDescription

// One library product per target, macOS 15 the floor, Swift 6 language mode. Every target keeps its
// rule files out of the build. A product that uses an Apple framework joins only behind
// canImport(Darwin), so the package resolves and builds on Linux.

let rules = ["AGENTS.md", "CLAUDE.md"]

let package = Package(
  name: "keel",
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "KeelFiles", targets: ["KeelFiles"]),
    .library(name: "KeelFixtures", targets: ["KeelFixtures"]),
    .library(name: "KeelJSONSchema", targets: ["KeelJSONSchema"]),
    .library(name: "KeelMCP", targets: ["KeelMCP"]),
    .library(name: "KeelText", targets: ["KeelText"]),
    .library(name: "KeelYAML", targets: ["KeelYAML"]),
  ],
  targets: [
    .target(name: "KeelFiles", exclude: rules),
    .testTarget(name: "KeelFilesTests", dependencies: ["KeelFiles", "KeelFixtures"]),
    .target(name: "KeelFixtures", exclude: rules),
    .testTarget(name: "KeelFixturesTests", dependencies: ["KeelFixtures"]),
    .target(name: "KeelJSONSchema", exclude: rules),
    .testTarget(name: "KeelJSONSchemaTests", dependencies: ["KeelJSONSchema", "KeelFixtures"]),
    .target(name: "KeelMCP", dependencies: ["KeelJSONSchema"], exclude: rules),
    .testTarget(
      name: "KeelMCPTests", dependencies: ["KeelMCP", "KeelJSONSchema", "KeelFixtures"]),
    .target(name: "KeelText", exclude: rules),
    .testTarget(name: "KeelTextTests", dependencies: ["KeelText"]),
    .target(name: "KeelYAML", exclude: rules),
    .testTarget(name: "KeelYAMLTests", dependencies: ["KeelYAML", "KeelFixtures"]),
  ],
  swiftLanguageModes: [.v6]
)
