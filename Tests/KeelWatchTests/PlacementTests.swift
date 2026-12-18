import Foundation
import Testing

@testable import KeelWatch

struct PlacementTests {
  private let roots = Roots(["/w/a", "/w/b/"])

  @Test func aPathAtOrBelowAWatchedPathKeepsItsSpelling() {
    #expect(roots.given == ["/w/a", "/w/b"])
    #expect(roots.place("/w/a/") == .under("/w/a"))
    #expect(roots.place("/w/a/x/y/") == .under("/w/a/x/y"))
    #expect(roots.place("/w/b/z") == .under("/w/b/z"))
  }

  @Test func pathsCompareByWholeComponents() {
    #expect(roots.place("/w/ab") == .outside)
    #expect(roots.place("/elsewhere") == .outside)
    #expect(Roots.path("/w/a", isWithin: "/") && Roots.path("/", isWithin: "/"))
  }

  @Test func aPathAboveWatchedPathsNamesThem() {
    #expect(roots.place("/w/") == .above(["/w/a", "/w/b"]))
    #expect(roots.place("/") == .above(["/w/a", "/w/b"]))
  }

  @Test func trailingSlashesGoButTheRootKeepsItsOwn() {
    #expect(Roots.trimmed("/w/a//") == "/w/a")
    #expect(Roots.trimmed("/") == "/")
  }

  /// FSEvents reports resolved paths, so a watched path behind a symbolic link is placed by its
  /// resolved spelling and handed on in its given one, even before it exists.
  @Test func aResolvedPathIsHandedOnInTheGivenSpelling() throws {
    let scratch = try Scratch()
    try scratch.folder("real")
    try FileManager.default.createSymbolicLink(
      atPath: scratch.path("link"), withDestinationPath: scratch.path("real"))
    let real = Roots.resolved(scratch.path("real"))
    #expect(real.hasSuffix("/real"))
    let roots = Roots([scratch.path("link"), scratch.path("link/missing/deeper")])
    #expect(roots.resolved == [real, real + "/missing/deeper"])
    #expect(roots.place(real + "/x/") == .under(scratch.path("link") + "/x"))
    #expect(roots.place(scratch.path("link/y")) == .under(scratch.path("link") + "/y"))
    #expect(Roots.resolved("/no-such-folder-\(UUID().uuidString)/x").hasSuffix("/x"))
  }

  @Test func aWatchedPathThatResolvesToTheRootKeepsItsSeparator() throws {
    let scratch = try Scratch()
    try FileManager.default.createSymbolicLink(
      atPath: scratch.path("top"), withDestinationPath: "/")
    let roots = Roots([scratch.path("top")])
    #expect(roots.resolved == ["/"])
    #expect(roots.place("/") == .under(scratch.path("top")))
    #expect(roots.place("/x/") == .under(scratch.path("top") + "/x"))
    #expect(Roots(["/"]).place("/x/") == .under("/x"))
  }
}
