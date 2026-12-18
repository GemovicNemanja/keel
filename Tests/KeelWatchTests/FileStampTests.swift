import Darwin
import Foundation
import KeelWatch
import Testing

struct FileStampTests {
  @Test func aStampChangesWithTheFileAndOnlyThen() throws {
    let scratch = try Scratch()
    try scratch.write("one.md", "first")
    let path = scratch.path("one.md")
    let before = try #require(FileStamp(path: path))
    #expect(FileStamp(path: path) == before)
    #expect(before.size == 5)
    #expect(before.inode != 0 && before.modified > 0 && before.changed >= before.modified)

    try scratch.write("one.md", "second")
    let written = try #require(FileStamp(path: path))
    #expect(written != before)
    #expect(written.inode == before.inode, "written in place")

    try scratch.write("other.md", "second")
    #expect(rename(scratch.path("other.md"), path) == 0)
    let replaced = try #require(FileStamp(path: path))
    #expect(replaced.inode != written.inode, "replaced by a rename")
    #expect(replaced.size == written.size)
  }

  @Test func aMissingFileHasNoStampAndALinkIsStampedItself() throws {
    let scratch = try Scratch()
    #expect(FileStamp(path: scratch.path("missing.md")) == nil)
    try scratch.write("target.md", "text")
    try FileManager.default.createSymbolicLink(
      atPath: scratch.path("link.md"), withDestinationPath: scratch.path("target.md"))
    let link = try #require(FileStamp(path: scratch.path("link.md")))
    #expect(link != FileStamp(path: scratch.path("target.md")))
  }

  @Test func aStoredStampComparesEqual() {
    let stamp = FileStamp(device: 1, inode: 2, size: 3, modified: 4, changed: 5)
    #expect(stamp == FileStamp(device: 1, inode: 2, size: 3, modified: 4, changed: 5))
    #expect(stamp != FileStamp(device: 1, inode: 2, size: 3, modified: 4, changed: 6))
  }
}
