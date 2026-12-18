import AppKit
import Foundation
import Testing

@testable import KeelMacEdge

/// Whether the opt-in macOS suites run (`KEEL_MACOS_TESTS=1`).
let macOSTestsEnabled = ProcessInfo.processInfo.environment["KEEL_MACOS_TESTS"] == "1"

/// Apple's tools and Security's translocation lookup, run for real on a disposable folder only:
/// nothing reaches the Trash, Gatekeeper is never asked, and nothing opens.
@Suite(.enabled(if: macOSTestsEnabled))
struct MacOSMoveSystemTests {
  private let system = ApplicationsMoveSystem()

  @Test func dittoCopiesTheBundleWithItsQuarantineAttribute() throws {
    let scratch = try Scratch()
    let bundle = try scratch.bundle("A.app", ["CFBundleShortVersionString": "1"])
    #expect(!system.isQuarantined(bundle))
    try system.run(
      "/usr/bin/xattr", ["-w", "com.apple.quarantine", "0081;00000000;test;", bundle],
      bound: .seconds(30))
    #expect(system.isQuarantined(bundle))

    try system.copy(bundle, to: scratch.at("B.app"))
    #expect(system.version(of: scratch.at("B.app")) == BundleVersion(release: [1], build: 0))
    #expect(system.isQuarantined(scratch.at("B.app")), "the copy keeps the attribute")
    try system.removeQuarantine(scratch.at("B.app"))
    #expect(!system.isQuarantined(scratch.at("B.app")))
    #expect(system.isQuarantined(bundle))

    #expect(throws: MoveStepError.self) {
      try system.copy(scratch.at("missing.app"), to: scratch.at("C.app"))
    }
  }

  @Test func aToolPastItsBoundIsKilled() throws {
    #expect(throws: MoveStepError.self) {
      try system.run("/bin/sleep", ["30"], bound: .zero)
    }
    #expect(throws: MoveStepError.self) {
      try system.run("/nonexistent/tool", [], bound: .seconds(5))
    }
  }

  /// Without the kill after the grace, the run would wait for the whole sleep and pass the limit.
  @Test(.timeLimit(.minutes(1)))
  func aToolThatIgnoresTheRequestToEndIsKilled() throws {
    #expect(throws: MoveStepError.self) {
      try system.run(
        "/bin/sh", ["-c", "trap '' TERM; exec /bin/sleep 600"], bound: .milliseconds(500),
        grace: .milliseconds(200))
    }
  }

  @Test func aRunningSystemAppIsOpenAndADisposableBundleIsNot() throws {
    let scratch = try Scratch()
    let bundle = try scratch.bundle("A.app", ["CFBundleShortVersionString": "1"])
    #expect(!system.isOpen(bundle))
    let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleURL)
      .map { $0.path(percentEncoded: false) }.first { $0.hasPrefix("/System/") }
    let open = try #require(running, "a system app such as the Dock runs in every session")
    #expect(system.isOpen(open))
    #expect(system.isOpen(open + "/"), "compared name by name")
  }

  @Test func aDisposableFolderIsNotTranslocated() throws {
    let scratch = try Scratch()
    #expect(Translocation.isAvailable(), "this macOS has the calls, so the lookup ran")
    #expect(Translocation.original(of: scratch.path) == nil)
    #expect(
      BundleOrigin.of(bundle: scratch.path) == BundleOrigin(path: scratch.path, translocated: false)
    )
    #expect(!BundleOrigin.main().translocated)
  }
}

/// A real registration with the hot key API, with no app on screen. It holds a combination no one
/// types for the moment the test runs, never presses it, and unregisters it.
@Suite(.enabled(if: macOSTestsEnabled))
@MainActor
struct MacOSHotKeyTests {
  @Test func aCombinationRegistersOnceExclusively() {
    let chord = HotKey(key: .function(12), modifiers: [.control, .option, .shift, .command]).chord
    guard let chord else {
      Issue.record("F12 has a chord")
      return
    }
    let first = CarbonHotKey()
    let second = CarbonHotKey()
    #expect(first.register(chord) {})
    #expect(!second.register(chord) {}, "one app holds a combination once")
    first.unregister()
    #expect(second.register(chord) {})
    second.unregister()
  }
}
