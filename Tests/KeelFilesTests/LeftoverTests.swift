import Foundation
import Testing

@testable import KeelFiles

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

@Suite struct LeftoverTests {
  @Test(arguments: [".x", ".test-write", ".a1-b2", ".0"])
  func acceptsASuffixOfLowercaseLettersDigitsAndHyphens(_ suffix: String) throws {
    #expect(try AtomicWriter(temporarySuffix: suffix).temporarySuffix == suffix)
  }

  @Test(arguments: ["", ".", "x-write", ".X", ".a b", ".a.b", ".a/b", ".a_b", "..a", ".\u{e9}"])
  func refusesAnyOtherSuffix(_ suffix: String) throws {
    #expect(
      caught { () throws(FileError) in try AtomicWriter(temporarySuffix: suffix) }
        == .invalidSuffix(suffix))
  }

  @Test func temporaryNamesAreHiddenUniqueAndNeverTheTargetsKind() throws {
    let name = try writer().temporaryName(for: "log-report.md")
    #expect(name.hasPrefix(".log-report.md."))
    #expect(name.hasSuffix(suffix))
    #expect(!name.hasSuffix(".md"))
    #expect(name.utf8.count == ".log-report.md.".utf8.count + 16 + suffix.utf8.count)
    let another = try writer().temporaryName(for: "log-report.md")
    #expect(name != another)
  }

  @Test func leftoverNamesAreExactlyTheTemporaryNames() throws {
    let writer = try writer()
    for _ in 0..<8 {
      #expect(writer.isLeftoverName(writer.temporaryName(for: "log-report.md")))
    }
    #expect(writer.isLeftoverName(".a b.md.0123456789abcdef" + suffix))
    #expect(writer.isLeftoverName(".x.y.md.0123456789abcdef" + suffix))
    #expect(writer.isLeftoverName("..md.0123456789abcdef" + suffix))
    #expect(writer.isLeftoverName(".\u{e9}.0123456789abcdef" + suffix))
    let similar = [
      "log-report.md.0123456789abcdef" + suffix,
      ".log-report.md.0123456789abcdef" + suffix + ".bak",
      ".log-report.md.0123456789abcdef" + suffix + "s",
      ".log-report.md.0123456789ABCDEF" + suffix,
      ".log-report.md.0123456789abcde" + suffix,
      ".log-report.md.0123456789abcdef0" + suffix,
      ".log-report.md.0123456789abcdeg" + suffix,
      ".log-report.md0123456789abcdef" + suffix,
      "..0123456789abcdef" + suffix,
      "...0123456789abcdef" + suffix,
      "....0123456789abcdef" + suffix,
      ".0123456789abcdef" + suffix,
      ".log-report.md.0123456789abcdef.other-write",
      suffix,
      "." + suffix,
      "log-report.md",
      "",
    ]
    for name in similar {
      #expect(!writer.isLeftoverName(name), "\(name)")
    }
  }

  @Test func theSweepRemovesLeftoversAndNothingElse() throws {
    let scratch = try Scratch()
    let leftover = ".a.md.0123456789abcdef" + suffix
    for path in ["root/", "root/sub/", "root/sub/deeper/", "outside/"] {
      try scratch.write(path + leftover, "partial")
      try scratch.write(path + "a.md", "kept")
    }
    try scratch.write("root/.a.md.0123456789abcdef.other-write", "another writer's")
    try FileManager.default.createDirectory(
      at: scratch.url("root/folder/" + leftover), withIntermediateDirectories: true)
    try scratch.link("root/linked", to: "outside")
    try scratch.link("root/.b.md.0123456789abcdef" + suffix, to: "outside/a.md")

    let sweep = try writer().sweepLeftovers(in: scratch.root)
    #expect(
      sweep.removed.map(\.path)
        == ["root/", "root/sub/", "root/sub/deeper/"].map {
          scratch.url($0 + leftover).path
        }.sorted())
    #expect(sweep.failed == [])
    #expect(
      try scratch.names("root") == [
        ".a.md.0123456789abcdef.other-write", ".b.md.0123456789abcdef" + suffix, "a.md", "folder",
        "linked", "sub",
      ])
    #expect(try scratch.names("root/sub") == ["a.md", "deeper"])
    #expect(try scratch.names("root/folder") == [leftover])
    #expect(try scratch.names("outside") == [leftover, "a.md"])
    #expect(try writer().sweepLeftovers(in: scratch.root) == LeftoverSweep(removed: [], failed: []))
  }

  @Test func aRootThatIsALinkOrMissingIsLeftAlone() throws {
    let scratch = try Scratch()
    let leftover = ".a.md.0123456789abcdef" + suffix
    try scratch.write("outside/" + leftover, "partial")
    try FileManager.default.removeItem(at: scratch.root)
    #expect(try writer().sweepLeftovers(in: scratch.root) == LeftoverSweep(removed: [], failed: []))
    try scratch.link("root", to: "outside")
    #expect(try writer().sweepLeftovers(in: scratch.root) == LeftoverSweep(removed: [], failed: []))
    #expect(try scratch.names("outside") == [leftover])
  }

  @Test(.enabled(if: permissionBitsApply))
  func aLeftoverThatCannotBeRemovedIsReportedAndStays() throws {
    let scratch = try Scratch()
    let leftover = ".a.md.0123456789abcdef" + suffix
    try scratch.write("root/ro/" + leftover, "partial")
    #expect(chmod(scratch.url("root/ro").path, 0o500) == 0)
    let sweep = try writer().sweepLeftovers(in: scratch.root)
    #expect(chmod(scratch.url("root/ro").path, 0o700) == 0)
    #expect(sweep.removed == [])
    #expect(sweep.failed.map(\.path) == [scratch.url("root/ro/" + leftover).path])
    #expect(try scratch.names("root/ro") == [leftover])
  }
}

@Suite struct SyncTests {
  @Test func aRefusedFullSyncFallsBackToFsync() throws {
    let scratch = try Scratch()
    try scratch.write("root/a", "x")
    let descriptor = try Posix.openFile(scratch.url("root/a").path, O_RDONLY)
    defer { Posix.closeFile(descriptor) }
    try Posix.sync(descriptor) { _ in -1 }
    try Posix.sync(descriptor)
  }

  @Test func aFullSyncThatSucceedsIsEnoughAndAFailedFsyncIsReported() throws {
    // No descriptor is -1: only the fallback reaches the kernel, and it fails.
    try Posix.sync(-1) { _ in 0 }
    #expect(throws: SystemError(code: EBADF)) { try Posix.sync(-1) { _ in -1 } }
  }
}
