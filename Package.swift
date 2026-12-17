// swift-tools-version: 6.0
import PackageDescription

// Keel's packages (PLAN.md section 2.1): one library product per target, macOS 15 the floor,
// Swift 6 language mode. Every target keeps its rule files out of the build. The products the plan
// marks Linux join on every platform; Darwin ones join only behind canImport(Darwin), so the
// package resolves and builds on Linux.

let rules = ["AGENTS.md", "CLAUDE.md"]

let package = Package(
  name: "keel",
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "KeelFixtures", targets: ["KeelFixtures"])
  ],
  targets: [
    .target(name: "KeelFixtures", exclude: rules),
    .testTarget(name: "KeelFixturesTests", dependencies: ["KeelFixtures"]),
  ],
  swiftLanguageModes: [.v6]
)
