import Foundation
import KeelFixtures
import Testing

@testable import KeelFiles

@Suite struct CrashPointTests {
  /// What a test does at a crash point: create a file, or replace one.
  enum Kind: String, CaseIterable, CustomStringConvertible {
    case creation
    case replacement
    var description: String { rawValue }
  }

  @Test func thePointsAreTheRegistrysPoints() throws {
    let registry = try SpecFolder.keel().json("files/crash-points.json")
    let points = try #require(registry["points"]?.array)
    try enumMatches(
      CrashPoint.allCases.map(\.rawValue), .array(points.compactMap { $0["point"] }))
    for point in points {
      let name = try #require(point["point"]?.string)
      #expect(point["operation"]?.string.map { name.hasPrefix($0 + ".") } == true)
    }
  }

  @Test(arguments: [
    (
      Kind.creation,
      [CrashPoint.afterTemporaryCreated, .afterTemporarySynced, .afterLink, .afterReplace]
    ),
    (Kind.replacement, [CrashPoint.afterTemporaryCreated, .afterTemporarySynced, .afterReplace]),
  ])
  func aWriteAsksAtEachPointItPassesInOrder(_ kind: Kind, _ expected: [CrashPoint]) throws {
    let scratch = try Scratch()
    try scratch.write("root/sub/a.md", "old")
    var asked: [CrashPoint] = []
    try writer().write(
      bytes("new"), to: scratch.target(kind == .creation ? "sub/b.md" : "sub/a.md"),
      expecting: kind == .creation ? .absent : .holding(bytes("old"))
    ) {
      asked.append($0)
      return false
    }
    #expect(asked == expected)
  }

  /// A crash at each point leaves the old file or the new one, whole; the sweep then removes every
  /// temporary file, and the next write starts from what is there.
  @Test(arguments: Kind.allCases, CrashPoint.allCases)
  func aCrashLeavesTheOldFileOrTheNewOneAndTheSweepSettlesIt(_ kind: Kind, _ point: CrashPoint)
    throws
  {
    guard kind == .creation || point != .afterLink else { return }
    let scratch = try Scratch()
    try scratch.write("root/sub/keep.md", "other")
    if kind == .replacement { try scratch.write("root/sub/a.md", "old") }
    let target = try scratch.target("sub/a.md")
    let old: String? = kind == .creation ? nil : "old"
    let expectation: FileExpectation = old.map { .holding(bytes($0)) } ?? .absent
    let stopped = caught { () throws(FileError) in
      try writer().write(bytes("new"), to: target, expecting: expectation) { $0 == point }
    }
    #expect(stopped == .stopped(at: point))

    // What a restart finds: the registry's `finds`.
    let replaced = point == .afterLink || point == .afterReplace
    #expect(scratch.text("root/sub/a.md") == (replaced ? "new" : old))
    let leftovers = try scratch.names("root/sub").filter { try writer().isLeftoverName($0) }
    #expect(leftovers.count == (point == .afterReplace ? 0 : 1))
    if point == .afterTemporarySynced || point == .afterLink {
      #expect(leftovers.map { scratch.text("root/sub/" + $0) } == ["new"])
    }

    // What recovery settles, and what holds afterwards.
    let sweep = try writer().sweepLeftovers(in: scratch.root)
    #expect(sweep.removed.map(\.lastPathComponent) == leftovers)
    #expect(sweep.failed == [])
    #expect(scratch.text("root/sub/a.md") == (replaced ? "new" : old))
    #expect(scratch.text("root/sub/keep.md") == "other")
    let after: [String] = (replaced || kind == .replacement) ? ["a.md", "keep.md"] : ["keep.md"]
    #expect(try scratch.names("root/sub") == after)

    let current = try writer().read(target)
    try writer().write(
      bytes("next"), to: target, expecting: current.map { .holding($0) } ?? .absent)
    #expect(scratch.text("root/sub/a.md") == "next")
  }
}
