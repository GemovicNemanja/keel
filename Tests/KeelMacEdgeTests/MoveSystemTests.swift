import Foundation
import Testing

@testable import KeelMacEdge

/// A unique folder under the temporary directory, removed when the test is done with it.
final class Scratch {
  let path: String

  init() throws {
    path =
      FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-mac-edge-\(UUID().uuidString)", isDirectory: true).path
    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(atPath: path) }

  /// A path below the folder.
  func at(_ relative: String) -> String { join(path, relative) }

  /// A bundle below the folder whose property list holds `values`. Name it without `.app`, so
  /// Launch Services, Gatekeeper and the Finder never take it for an app.
  func bundle(_ relative: String, _ values: [String: String]) throws -> String {
    let bundle = at(relative)
    let contents = join(bundle, "Contents")
    try FileManager.default.createDirectory(atPath: contents, withIntermediateDirectories: true)
    let data = try PropertyListSerialization.data(
      fromPropertyList: values, format: .xml, options: 0)
    try data.write(to: URL(fileURLWithPath: join(contents, "Info.plist")))
    return bundle
  }
}

/// The platform's steps that only touch a disposable folder: no tool runs, nothing reaches the
/// Trash, and nothing opens.
struct MoveSystemTests {
  private let system = ApplicationsMoveSystem()

  @Test func aBundlesVersionIsReadFromItsPropertyList() throws {
    let scratch = try Scratch()
    let named = try scratch.bundle(
      "A", ["CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "45"])
    #expect(system.version(of: named) == BundleVersion(release: [1, 2, 3], build: 45))
    let unbuilt = try scratch.bundle("B", ["CFBundleShortVersionString": "2"])
    #expect(system.version(of: unbuilt) == BundleVersion(release: [2], build: 0))
    let unnamed = try scratch.bundle("C", ["CFBundleVersion": "1"])
    #expect(system.version(of: unnamed) == nil)
    #expect(system.version(of: scratch.at("missing")) == nil)
  }

  @Test func foldersAreMadeRenamedAndRemoved() throws {
    let scratch = try Scratch()
    let folder = scratch.at("Applications/inner")
    #expect(!system.exists(folder) && !system.isWritable(folder))
    try system.makeFolder(folder)
    #expect(system.exists(folder) && system.isWritable(folder))
    try Data("x".utf8).write(to: URL(fileURLWithPath: scratch.at("file")))
    #expect(!system.isWritable(scratch.at("file")), "a file is not a folder")

    try system.rename(folder, to: scratch.at("Applications/renamed"))
    #expect(!system.exists(folder) && system.exists(scratch.at("Applications/renamed")))
    #expect(throws: MoveStepError.self) { try system.rename(folder, to: scratch.at("again")) }

    try system.remove(scratch.at("Applications"))
    #expect(!system.exists(scratch.at("Applications")))
    #expect(throws: MoveStepError.self) { try system.remove(scratch.at("Applications")) }
  }

  @Test func aDanglingLinkExists() throws {
    let scratch = try Scratch()
    try FileManager.default.createSymbolicLink(
      atPath: scratch.at("link"), withDestinationPath: scratch.at("gone"))
    #expect(system.exists(scratch.at("link")))
  }

  @Test func theOpenerWaitsForThisProcessAndThenOpensTheApp() {
    let script = ApplicationsMoveSystem.openScript(wait: .seconds(30))
    #expect(script.contains("/bin/kill -0 \"$1\""))
    #expect(script.contains("-lt 120 ]"))
    #expect(script.hasSuffix("exec /usr/bin/open \"$2\""))
    #expect(ApplicationsMoveSystem.openScript(wait: .zero).contains("-lt 1 ]"))
    #expect(ApplicationsMoveSystem.openScript(wait: .milliseconds(600)).contains("-lt 3 ]"))
  }

  @Test func theBoundsHaveTheirDefaults() {
    #expect(system.assessBound == .seconds(60))
    #expect(system.stepBound == .seconds(300))
    #expect(system.openWait == .seconds(30))
  }
}
