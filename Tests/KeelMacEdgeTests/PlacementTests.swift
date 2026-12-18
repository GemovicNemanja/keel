import Testing

@testable import KeelMacEdge

/// The placement cases, on invented paths judged as written: nothing is read from the disk.
struct PlacementTests {
  private let home = "/home/someone"
  private let locations = InstalledLocations(appName: "Example.app", home: "/home/someone")
  private let buildFolders = [
    BuildFolder(["apps", "macos", "build"]), BuildFolder(["dist", "*"]),
  ]

  private func judged(_ path: String, translocated: Bool = false, home: String? = "/home/someone")
    -> Placement
  {
    Placement(
      origin: BundleOrigin(path: path, translocated: translocated),
      locations: InstalledLocations(appName: "Example.app", home: home),
      buildFolders: buildFolders)
  }

  @Test func theLocationsAreTheTwoApplicationsFolders() {
    #expect(locations.shared == "/Applications/Example.app")
    #expect(locations.personalFolder == "/home/someone/Applications")
    #expect(locations.personal == "/home/someone/Applications/Example.app")
    #expect(
      locations.all == ["/Applications/Example.app", "/home/someone/Applications/Example.app"])
    let homeless = InstalledLocations(appName: "Example.app", home: nil)
    #expect(homeless.personal == nil)
    #expect(homeless.all == ["/Applications/Example.app"])
  }

  @Test func onlyTheTwoApplicationsFoldersAreInstalled() {
    for path in [
      "/home/someone/Applications/Example.app", "/home/someone/Applications/Example.app/",
      "/home/someone//Applications/./Example.app", "/Applications/Example.app",
    ] {
      let placement = judged(path)
      #expect(placement == .installed, "\(path)")
      #expect(placement.isInstalled && !placement.offersMove && placement.bundle == nil)
    }
  }

  @Test func theBuildFoldersNeitherTouchTheItemNorOfferTheMove() {
    for path in [
      "/home/someone/src/example/dist/build/Example.app",
      "/home/someone/src/example/dist/Example-0123456789ab/Example.app",
      "/home/someone/Code/example/apps/macos/build/Example.app",
      "/home/someone/example-work/feat-x/apps/macos/build/Example.app/",
    ] {
      let placement = judged(path)
      #expect(placement == .build(bundle: path), "\(path)")
      #expect(!placement.isInstalled && !placement.offersMove && placement.bundle == path)
    }
  }

  @Test func everyOtherCopyOffersTheMove() {
    for path in [
      "/home/someone/Downloads/Example.app",
      "/home/someone/Downloads/dist/Example.app",
      "/home/someone/Code/example/apps/macos/Example.app",
      "/home/someone/Code/example/apps/macos/build/Other.app",
      "/home/someone/Applications/.Example.app.updating.42",
      "/home/someone/Applications/Other/Example.app",
      "/home/other/Applications/Example.app",
      "/home/someone/Applications/Example copy.app",
      "Applications/Example.app",
      "/Volumes/Example/Example.app",
    ] {
      let placement = judged(path)
      #expect(placement == .elsewhere(bundle: path), "\(path)")
      #expect(!placement.isInstalled && placement.offersMove && placement.bundle == path)
    }
  }

  @Test func aTranslocatedCopyIsNeverInstalled() {
    #expect(
      judged("/Applications/Example.app", translocated: true)
        == .elsewhere(bundle: "/Applications/Example.app"))
    #expect(judged("/Applications/Example.app", translocated: false) == .installed)
    #expect(judged("/home/someone/Downloads/Example.app", translocated: true).offersMove)
  }

  @Test func withoutTheLoginHomeOnlyTheSharedFolderIsKnown() {
    #expect(judged("/Applications/Example.app", home: nil) == .installed)
    #expect(judged("/home/someone/Applications/Example.app", home: nil).offersMove)
  }

  @Test func noBuildFoldersMeansNoBuildCopies() {
    let placement = Placement(
      origin: BundleOrigin(path: "/x/apps/macos/build/Example.app", translocated: false),
      locations: locations, buildFolders: [])
    #expect(placement.offersMove)
    #expect(!BuildFolder([]).holds(["x"]), "an empty folder holds nothing")
  }
}
