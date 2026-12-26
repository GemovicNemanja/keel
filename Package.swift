// swift-tools-version: 6.0
import PackageDescription

// One library product per target, macOS 15 the floor, Swift 6 language mode. Every target keeps its
// rule files out of the build. A product that uses an Apple framework joins only behind
// canImport(Darwin), below, so the package resolves and builds on Linux.

let rules = ["AGENTS.md", "CLAUDE.md"]

var products: [Product] = [
  .library(name: "KeelDesignConfig", targets: ["KeelDesignConfig"]),
  .library(name: "KeelFiles", targets: ["KeelFiles"]),
  .library(name: "KeelFixtures", targets: ["KeelFixtures"]),
  .library(name: "KeelJSONSchema", targets: ["KeelJSONSchema"]),
  .library(name: "KeelMCP", targets: ["KeelMCP"]),
  .library(name: "KeelSettings", targets: ["KeelSettings"]),
  .library(name: "KeelText", targets: ["KeelText"]),
  .library(name: "KeelYAML", targets: ["KeelYAML"]),
]

var targets: [Target] = [
  // The default configuration is compiled in from spec/design/default.json, which the
  // target's default.json links to, so it has one home and needs no resource bundle.
  .target(
    name: "KeelDesignConfig", exclude: rules, resources: [.embedInCode("default.json")]),
  .testTarget(name: "KeelDesignConfigTests", dependencies: ["KeelDesignConfig", "KeelFixtures"]),
  .target(name: "KeelFiles", exclude: rules),
  .testTarget(name: "KeelFilesTests", dependencies: ["KeelFiles", "KeelFixtures"]),
  .target(name: "KeelFixtures", exclude: rules),
  .testTarget(name: "KeelFixturesTests", dependencies: ["KeelFixtures"]),
  .target(name: "KeelJSONSchema", exclude: rules),
  .testTarget(name: "KeelJSONSchemaTests", dependencies: ["KeelJSONSchema", "KeelFixtures"]),
  .target(name: "KeelMCP", dependencies: ["KeelJSONSchema"], exclude: rules),
  .testTarget(
    name: "KeelMCPTests", dependencies: ["KeelMCP", "KeelJSONSchema", "KeelFixtures"]),
  .target(name: "KeelSettings", dependencies: ["KeelYAML"], exclude: rules),
  .testTarget(
    name: "KeelSettingsTests", dependencies: ["KeelSettings", "KeelYAML", "KeelFixtures"]),
  .target(name: "KeelText", exclude: rules),
  .testTarget(name: "KeelTextTests", dependencies: ["KeelText"]),
  .target(name: "KeelYAML", exclude: rules),
  .testTarget(name: "KeelYAMLTests", dependencies: ["KeelYAML", "KeelFixtures"]),
]

#if canImport(Darwin)
  products += [
    .library(name: "KeelCharts", targets: ["KeelCharts"]),
    .library(name: "KeelDesign", targets: ["KeelDesign"]),
    .library(name: "KeelSnapshots", targets: ["KeelSnapshots"]),
  ]
  targets += [
    .target(name: "KeelCharts", dependencies: ["KeelDesign", "KeelDesignConfig"], exclude: rules),
    .testTarget(
      name: "KeelChartsTests",
      dependencies: ["KeelCharts", "KeelDesign", "KeelDesignConfig", "KeelSnapshots"]),
    // The default text face's files, registered for the process at the first face lookup.
    .target(
      name: "KeelDesign", dependencies: ["KeelDesignConfig", "KeelText"], exclude: rules,
      resources: [.copy("Fonts")]),
    .testTarget(
      name: "KeelDesignTests",
      dependencies: ["KeelDesign", "KeelDesignConfig", "KeelFixtures", "KeelSnapshots"]),
    .target(name: "KeelSnapshots", exclude: rules),
    .testTarget(name: "KeelSnapshotsTests", dependencies: ["KeelSnapshots"]),
  ]
#endif

let package = Package(
  name: "keel",
  platforms: [.macOS(.v15)],
  products: products,
  targets: targets,
  swiftLanguageModes: [.v6]
)

#if canImport(Darwin)
  package.products += [
    .library(name: "KeelMacEdge", targets: ["KeelMacEdge"]),
    .library(name: "KeelWatch", targets: ["KeelWatch"]),
  ]
  package.targets += [
    .target(name: "KeelMacEdge", exclude: rules),
    .testTarget(name: "KeelMacEdgeTests", dependencies: ["KeelMacEdge"]),
    .target(name: "KeelWatch", exclude: rules),
    .testTarget(name: "KeelWatchTests", dependencies: ["KeelWatch"]),
  ]
#endif
