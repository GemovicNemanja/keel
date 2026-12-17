import Foundation
import Testing

@testable import KeelFiles

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

@Suite struct WriteTests {
  @Test func createsAFileAndTheFoldersOnTheWay() throws {
    let scratch = try Scratch()
    let target = try scratch.target("no/such/b.md")
    #expect(try writer().read(target) == nil)
    try writer().write(bytes("new"), to: target, expecting: .absent)
    #expect(scratch.text("root/no/such/b.md") == "new")
    #expect(try writer().read(target) == bytes("new"))
    #expect(try scratch.names("root/no/such") == ["b.md"])
  }

  @Test func replacesAFileHoldingTheExpectedBytes() throws {
    let scratch = try Scratch()
    try scratch.write("root/a.md", "one")
    try writer().write(bytes("two"), to: scratch.target("a.md"), expecting: .holding(bytes("one")))
    #expect(scratch.text("root/a.md") == "two")
    #expect(try scratch.names("root") == ["a.md"])
  }

  @Test func writesEmptyAndLargeFiles() throws {
    let scratch = try Scratch()
    let large = (0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }
    try writer().write([], to: scratch.target("empty"), expecting: .absent)
    try writer().write(large, to: scratch.target("large"), expecting: .absent)
    #expect(try writer().read(scratch.target("empty")) == [])
    #expect(try writer().read(scratch.target("large")) == large)
  }

  @Test func holdsTheTargetToTheExpectation() throws {
    let scratch = try Scratch()
    try scratch.write("root/a.md", "one")
    let target = try scratch.target("a.md")
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: target, expecting: .absent)
      }
        == .exists(current: bytes("one")))
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: target, expecting: .holding(bytes("stale")))
      }
        == .conflict(current: bytes("one")))
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("no/such/c.md"), expecting: .holding([]))
      } == .conflict(current: nil))
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("b.md"), expecting: .holding([]))
      }
        == .conflict(current: nil))
    try FileManager.default.createDirectory(
      at: scratch.url("root/d.md"), withIntermediateDirectories: false)
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("d.md"), expecting: .absent)
      }
        == .exists(current: nil))
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("d.md"), expecting: .holding([]))
      }
        == .conflict(current: nil))
    #expect(
      caught { () throws(FileError) in try writer().read(scratch.target("d.md")) } == .notAFile)
    try scratch.write("root/file", "x")
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("file/c.md"), expecting: .absent)
      }
        == .notADirectory)
    #expect(
      caught { () throws(FileError) in try writer().read(scratch.target("file/c.md")) }
        == .notADirectory)
    #expect(scratch.text("root/a.md") == "one")
    #expect(try scratch.names("root") == ["a.md", "d.md", "file"])
  }

  @Test func linksOnTheWayOrAtTheTargetLeaveTheRoot() throws {
    let scratch = try Scratch()
    try scratch.write("outside/a.md", "outside")
    try scratch.link("root/linked", to: "outside")
    try scratch.link("root/a.md", to: "outside/a.md")
    let refusals: [FileError?] = [
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("linked/new.md"), expecting: .absent)
      },
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("a.md"), expecting: .absent)
      },
      caught { () throws(FileError) in
        try writer().write(
          bytes("x"), to: scratch.target("a.md"), expecting: .holding(bytes("outside")))
      },
      caught { () throws(FileError) in try writer().read(scratch.target("a.md")) },
      caught { () throws(FileError) in try writer().read(scratch.target("linked/a.md")) },
    ]
    #expect(refusals.allSatisfy { $0 == .outsideRoot })
    #expect(try scratch.names("outside") == ["a.md"])
    #expect(scratch.text("outside/a.md") == "outside")
  }

  @Test func aRootThatIsALinkOrGoneIsRefused() throws {
    let scratch = try Scratch()
    try FileManager.default.createDirectory(
      at: scratch.url("outside"), withIntermediateDirectories: false)
    try FileManager.default.moveItem(at: scratch.root, to: scratch.url("moved"))
    try scratch.link("root", to: "outside")
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("b.md"), expecting: .absent)
      }
        == .outsideRoot)
    try FileManager.default.removeItem(at: scratch.root)
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("b.md"), expecting: .absent)
      }
        == .rootUnavailable)
    #expect(
      caught { () throws(FileError) in try writer().read(scratch.target("b.md")) }
        == .rootUnavailable)
    try scratch.write("root", "a file")
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target("b.md"), expecting: .absent)
      }
        == .rootUnavailable)
    #expect(try scratch.names("outside") == [])
  }

  @Test func aRootGivenWithAFinalSlashIsTheSameRoot() throws {
    let scratch = try Scratch()
    let root = URL(fileURLWithPath: scratch.root.path + "/")
    try writer().write(bytes("x"), to: FileTarget(root: root, path: "a/b"), expecting: .absent)
    #expect(scratch.text("root/a/b") == "x")
  }

  @Test func aFolderReplacedAfterTheWalkLeavesTheRoot() throws {
    let scratch = try Scratch()
    try scratch.write("root/sub/a.md", "one")
    let refused = caught { () throws(FileError) in
      try writer().write(
        bytes("two"), to: scratch.target("sub/a.md"), expecting: .holding(bytes("one"))
      ) {
        point in
        if point == .afterTemporarySynced {
          // The same name, another folder: only its identity tells them apart.
          try? FileManager.default.moveItem(at: scratch.url("root/sub"), to: scratch.url("away"))
          try? scratch.write("root/sub/a.md", "one")
        }
        return false
      }
    }
    #expect(refused == .outsideRoot)
    #expect(scratch.text("away/a.md") == "one")
    #expect(scratch.text("root/sub/a.md") == "one")
  }

  @Test func aRootThatVanishesBeforeTheReplacementIsUnavailable() throws {
    let scratch = try Scratch()
    try scratch.write("root/a.md", "one")
    let refused = caught { () throws(FileError) in
      try writer().write(
        bytes("two"), to: scratch.target("a.md"), expecting: .holding(bytes("one"))
      ) {
        point in
        if point == .afterTemporarySynced {
          try? FileManager.default.moveItem(at: scratch.root, to: scratch.url("away"))
        }
        return false
      }
    }
    #expect(refused == .rootUnavailable)
    #expect(scratch.text("away/a.md") == "one")
  }

  @Test func aTargetChangedDuringTheWriteIsAConflict() throws {
    let scratch = try Scratch()
    try scratch.write("root/a.md", "one")
    let refused = caught { () throws(FileError) in
      try writer().write(
        bytes("two"), to: scratch.target("a.md"), expecting: .holding(bytes("one"))
      ) {
        point in
        if point == .afterTemporarySynced { try? scratch.write("root/a.md", "edited") }
        return false
      }
    }
    #expect(refused == .conflict(current: bytes("edited")))
    #expect(scratch.text("root/a.md") == "edited")
    #expect(try scratch.names("root") == ["a.md"])
  }

  @Test(.enabled(if: permissionBitsApply))
  func aFailedTemporaryWriteLeavesTheTargetAndNoTemporaryFile() throws {
    let scratch = try Scratch()
    try scratch.write("root/ro/a.md", "before")
    #expect(chmod(scratch.url("root/ro").path, 0o500) == 0)
    let refused = caught { () throws(FileError) in
      try writer().write(
        bytes("after"), to: scratch.target("ro/a.md"), expecting: .holding(bytes("before")))
    }
    #expect(chmod(scratch.url("root/ro").path, 0o700) == 0)
    #expect(refused == .system(code: EACCES))
    #expect(scratch.text("root/ro/a.md") == "before")
    #expect(try scratch.names("root/ro") == ["a.md"])
  }

  @Test func aReplacementKeepsThePermissionBits() throws {
    let scratch = try Scratch()
    try scratch.write("root/a.md", "one")
    #expect(chmod(scratch.url("root/a.md").path, 0o640) == 0)
    try writer().write(bytes("two"), to: scratch.target("a.md"), expecting: .holding(bytes("one")))
    let attributes = try FileManager.default.attributesOfItem(atPath: scratch.url("root/a.md").path)
    #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o640)
  }

  @Test func refusesATargetNamedLikeATemporaryFile() throws {
    let scratch = try Scratch()
    let name = ".a.md.0123456789abcdef" + suffix
    #expect(
      caught { () throws(FileError) in
        try writer().write(bytes("x"), to: scratch.target(name), expecting: .absent)
      }
        == .invalidPath(name))
    #expect(try scratch.names("root") == [])
  }

  @Test(arguments: ["", "/a", "a/", "a//b", ".", "..", "a/./b", "a/../b", "a\u{0}b"])
  func refusesAPathThatIsNotRelativeSegments(_ path: String) throws {
    let scratch = try Scratch()
    #expect(
      caught { () throws(FileError) in try FileTarget(root: scratch.root, path: path) }
        == .invalidPath(path))
  }

  @Test func acceptsRelativeSegments() throws {
    let scratch = try Scratch()
    let target = try scratch.target("a/.hidden/b c.md")
    #expect(target.path == "a/.hidden/b c.md")
    #expect(target.root == scratch.root)
  }
}

@Suite struct LinkTests {
  /// A writer whose hard links fail with `code`, after `before` runs.
  static func writer(
    failingWith code: Int32, before: @escaping @Sendable (String) -> Void = { _ in }
  ) throws(FileError) -> AtomicWriter {
    try AtomicWriter(temporarySuffix: suffix) { _, to in
      before(to)
      return code
    }
  }

  @Test func aCreationFindingAFileThatAppearedReportsIt() throws {
    let scratch = try Scratch()
    let writer = try Self.writer(failingWith: EEXIST) { path in
      _ = FileManager.default.createFile(atPath: path, contents: Data("first".utf8))
    }
    #expect(
      caught { () throws(FileError) in
        try writer.write(bytes("x"), to: scratch.target("a.md"), expecting: .absent)
      }
        == .exists(current: bytes("first")))
    #expect(scratch.text("root/a.md") == "first")
    #expect(try scratch.names("root") == ["a.md"])
  }

  @Test func aCreationFindingSomethingElseThatAppearedReportsIt() throws {
    let scratch = try Scratch()
    #expect(
      caught { () throws(FileError) in
        try Self.writer(failingWith: EEXIST).write(
          bytes("x"), to: scratch.target("a"), expecting: .absent)
      } == .exists(current: nil))
    #expect(try scratch.names("root") == [])
  }

  @Test(arguments: [ENOTSUP, EOPNOTSUPP, ENOSYS, EPERM])
  func aVolumeWithoutHardLinksGetsTheRename(_ code: Int32) throws {
    let scratch = try Scratch()
    var points: [CrashPoint] = []
    try Self.writer(failingWith: code).write(
      bytes("x"), to: scratch.target("a"), expecting: .absent
    ) {
      points.append($0)
      return false
    }
    #expect(points == [.afterTemporaryCreated, .afterTemporarySynced, .afterReplace])
    #expect(scratch.text("root/a") == "x")
    #expect(try scratch.names("root") == ["a"])
  }

  @Test(.enabled(if: permissionBitsApply))
  func aTemporaryNameThatCannotBeRemovedAfterTheLinkIsLeftForTheSweep() throws {
    let scratch = try Scratch()
    let folder = scratch.url("root/ro").path
    try scratch.write("root/ro/keep.md", "other")
    let writer = try AtomicWriter(temporarySuffix: suffix) { from, to in
      let made = link(from, to) == 0 ? 0 : errno
      _ = chmod(folder, 0o500)
      return made
    }
    try writer.write(bytes("new"), to: scratch.target("ro/a.md"), expecting: .absent)
    #expect(chmod(folder, 0o700) == 0)
    #expect(scratch.text("root/ro/a.md") == "new")
    let leftovers = try scratch.names("root/ro").filter { writer.isLeftoverName($0) }
    #expect(leftovers.count == 1)
    #expect(writer.sweepLeftovers(in: scratch.root).removed.map(\.lastPathComponent) == leftovers)
    #expect(try scratch.names("root/ro") == ["a.md", "keep.md"])
  }

  @Test func aFileReplacedRightAfterThePlacementIsReported() throws {
    let scratch = try Scratch()
    let writer = try AtomicWriter(temporarySuffix: suffix) { from, to in
      guard link(from, to) == 0 else { return errno }
      _ = unlink(to)
      _ = FileManager.default.createFile(atPath: to, contents: Data("another".utf8))
      return 0
    }
    #expect(
      caught { () throws(FileError) in
        try writer.write(bytes("x"), to: scratch.target("a.md"), expecting: .absent)
      } == .outsideRoot)
    #expect(scratch.text("root/a.md") == "another")
    #expect(try scratch.names("root") == ["a.md"])
  }

  @Test func anotherLinkFailureIsReportedAndCleanedUp() throws {
    let scratch = try Scratch()
    #expect(
      caught { () throws(FileError) in
        try Self.writer(failingWith: EACCES).write(
          bytes("x"), to: scratch.target("a"), expecting: .absent)
      } == .system(code: EACCES))
    #expect(try scratch.names("root") == [])
  }
}
