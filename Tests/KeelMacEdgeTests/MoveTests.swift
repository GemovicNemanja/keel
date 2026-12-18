import Synchronization
import Testing

@testable import KeelMacEdge

/// A file system of paths with the tools' answers set per test. Every step that changes
/// something, and every Gatekeeper assessment, is recorded in order. Nothing reaches the disk.
final class FakeMoveSystem: MoveSystem {
  struct State {
    var present: Set<String> = []
    var writable: Set<String> = ["/Applications", "/home/someone/Applications"]
    var versions: [String: BundleVersion] = [:]
    var open: Set<String> = []
    var quarantined: Set<String> = []
    var gatekeeperRefuses = false
    var copyFails = false
    var renameFails = false
    var openFails = false
    var trashFails = false
    var steps: [String] = []
  }

  let state: Mutex<State>

  init(_ present: [String], _ change: (inout State) -> Void = { _ in }) {
    var state = State(present: Set(present))
    change(&state)
    self.state = Mutex(state)
  }

  var steps: [String] { state.withLock { $0.steps } }

  private func step(
    _ text: String, failing: KeyPath<State, Bool>? = nil, _ change: (inout State) -> Void
  )
    throws(MoveStepError)
  {
    let failed = state.withLock { state in
      state.steps.append(text)
      if let failing, state[keyPath: failing] { return true }
      change(&state)
      return false
    }
    if failed { throw MoveStepError(reason: "refused") }
  }

  func exists(_ path: String) -> Bool { state.withLock { $0.present.contains(path) } }
  func version(of bundle: String) -> BundleVersion? { state.withLock { $0.versions[bundle] } }
  func isWritable(_ folder: String) -> Bool { state.withLock { $0.writable.contains(folder) } }
  func makeFolder(_ folder: String) throws(MoveStepError) {
    try step("mkdir \(folder)") { $0.present.insert(folder) }
  }
  func isOpen(_ bundle: String) -> Bool { state.withLock { $0.open.contains(bundle) } }
  func copy(_ from: String, to: String) throws(MoveStepError) {
    try step("ditto \(from) \(to)", failing: \.copyFails) { $0.present.insert(to) }
  }
  func isQuarantined(_ bundle: String) -> Bool {
    // The copy carries the attribute of the bundle it was made from.
    state.withLock {
      !$0.quarantined.isEmpty && ($0.quarantined.contains(bundle) || bundle.contains(".moving."))
    }
  }
  func gatekeeperAccepts(_ bundle: String) -> Bool {
    state.withLock {
      $0.steps.append("spctl \(bundle)")
      return !$0.gatekeeperRefuses
    }
  }
  func removeQuarantine(_ bundle: String) throws(MoveStepError) {
    try step("unquarantine \(bundle)") { $0.quarantined.remove(bundle) }
  }
  func rename(_ from: String, to: String) throws(MoveStepError) {
    try step("mv \(from) \(to)", failing: from.contains(".moving.") ? \.renameFails : nil) {
      $0.present.remove(from)
      $0.present.insert(to)
    }
  }
  func trash(_ path: String) throws(MoveStepError) {
    try step("trash \(path)", failing: \.trashFails) { $0.present.remove(path) }
  }
  func remove(_ path: String) throws(MoveStepError) {
    try step("rm \(path)") { $0.present.remove(path) }
  }
  func open(_ app: String, after processID: Int32) throws(MoveStepError) {
    try step("open after \(processID) \(app)", failing: \.openFails) { _ in }
  }
}

struct MoveTests {
  private static let downloaded = "/home/someone/Downloads/Example.app"
  private static let shared = "/Applications/Example.app"
  private static let personal = "/home/someone/Applications/Example.app"

  private func moved(_ system: FakeMoveSystem, bundle: String = downloaded)
    -> (outcome: MoveOutcome, notes: [MoveNote])
  {
    let locations = InstalledLocations(appName: "Example.app", home: "/home/someone")
    return moveToApplications(
      MoveRequest(bundle: bundle, locations: locations, processID: 42), system: system)
  }

  private func version(_ release: [UInt64], _ build: UInt64) -> BundleVersion {
    BundleVersion(release: release, build: build)
  }

  @Test func aDownloadMovesToTheSharedFolderOpensFromThereAndGoesToTheTrash() {
    let system = FakeMoveSystem([Self.downloaded, "/Applications"]) {
      $0.quarantined = [Self.downloaded]
    }
    let (outcome, notes) = moved(system)
    #expect(outcome == .moved(app: Self.shared))
    #expect(
      system.steps == [
        "ditto \(Self.downloaded) /Applications/.Example.app.moving.42",
        "spctl /Applications/.Example.app.moving.42",
        "unquarantine /Applications/.Example.app.moving.42",
        "mv /Applications/.Example.app.moving.42 \(Self.shared)",
        "open after 42 \(Self.shared)",
        "trash \(Self.downloaded)",
      ])
    #expect(notes.isEmpty)
  }

  @Test func aCopyGatekeeperRefusesKeepsItsQuarantineAttribute() {
    let system = FakeMoveSystem([Self.downloaded]) {
      $0.quarantined = [Self.downloaded]
      $0.gatekeeperRefuses = true
    }
    let (outcome, notes) = moved(system)
    #expect(outcome == .moved(app: Self.shared))
    #expect(!system.steps.contains { $0.hasPrefix("unquarantine") })
    #expect(notes == [.quarantineKept(path: "/Applications/.Example.app.moving.42")])

    // A copy that carries no attribute is never assessed.
    let clean = FakeMoveSystem([Self.downloaded])
    _ = moved(clean)
    #expect(!clean.steps.contains { $0.hasPrefix("spctl") })
  }

  @Test func withoutTheSharedFolderTheCopyGoesToTheHomeFolderMadeForIt() {
    let system = FakeMoveSystem([Self.downloaded]) { $0.writable = ["/home/someone/Applications"] }
    #expect(moved(system).outcome == .moved(app: Self.personal))
    #expect(system.steps.first == "mkdir /home/someone/Applications")

    let nowhere = FakeMoveSystem([Self.downloaded]) { $0.writable = [] }
    #expect(moved(nowhere).outcome == .failed(.noFolder))
    #expect(!nowhere.steps.contains { $0.hasPrefix("ditto") })

    // Without the login home there is no other folder to try.
    let homeless = moveToApplications(
      MoveRequest(
        bundle: Self.downloaded, locations: InstalledLocations(appName: "Example.app", home: nil),
        processID: 42),
      system: FakeMoveSystem([Self.downloaded]) { $0.writable = [] })
    #expect(homeless.outcome == .failed(.noFolder))
  }

  @Test func anInstalledCopyIsReplacedWhenOlderOrTheSameAndOpenedWhenNewer() {
    for (theirs, replaced) in [
      (version([0, 9, 0], 900), true), (version([0, 10, 0], 1000), true),
      (version([0, 10, 0], 1001), false), (version([0, 11, 0], 1), false),
    ] {
      let system = FakeMoveSystem([Self.downloaded, Self.personal]) {
        $0.versions = [Self.downloaded: self.version([0, 10, 0], 1000), Self.personal: theirs]
      }
      let (outcome, notes) = moved(system)
      if replaced {
        // The installed copy is the one replaced, even with the shared folder writable, so the
        // Mac never holds two; the old one goes to the Trash.
        #expect(outcome == .moved(app: Self.personal), "\(theirs)")
        #expect(
          system.steps == [
            "ditto \(Self.downloaded) /home/someone/Applications/.Example.app.moving.42",
            "mv \(Self.personal) /home/someone/Applications/.Example.app.replaced.42",
            "mv /home/someone/Applications/.Example.app.moving.42 \(Self.personal)",
            "trash /home/someone/Applications/.Example.app.replaced.42",
            "open after 42 \(Self.personal)",
            "trash \(Self.downloaded)",
          ])
      } else {
        // A newer one is never replaced: it opens, and this copy stays.
        #expect(outcome == .newerInstalled(app: Self.personal), "\(theirs)")
        #expect(system.steps == ["open after 42 \(Self.personal)"])
        #expect(notes == [.newerInstalled(path: Self.personal)])
      }
    }
  }

  @Test func anInstalledCopyWithoutAReadableVersionIsReplaced() {
    let system = FakeMoveSystem([Self.downloaded, Self.shared])
    #expect(moved(system).outcome == .moved(app: Self.shared))
    #expect(system.steps.contains("trash /Applications/.Example.app.replaced.42"))
  }

  @Test func anOpenInstalledCopyIsLeftAlone() {
    let system = FakeMoveSystem([Self.downloaded, Self.shared]) { $0.open = [Self.shared] }
    #expect(moved(system).outcome == .failed(.installedOpen))
    #expect(system.steps.isEmpty)
  }

  @Test func aFailedStepChangesNothingAndKeepsThisCopy() {
    // The copy fails: what it left goes, and nothing else changes.
    let copyFails = FakeMoveSystem([Self.downloaded]) { $0.copyFails = true }
    let copied = moved(copyFails)
    #expect(copied.outcome == .failed(.copyFailed))
    #expect(copyFails.steps.last == "rm /Applications/.Example.app.moving.42")
    #expect(copyFails.exists(Self.downloaded))
    #expect(
      copied.notes
        == [
          .stepFailed(path: "/Applications/.Example.app.moving.42", error: .init(reason: "refused"))
        ])

    // The rename into place fails: the installed copy is put back.
    let renameFails = FakeMoveSystem([Self.downloaded, Self.shared]) { $0.renameFails = true }
    #expect(moved(renameFails).outcome == .failed(.replaceFailed))
    #expect(renameFails.exists(Self.shared) && renameFails.exists(Self.downloaded))
    #expect(!renameFails.steps.contains { $0.hasPrefix("trash") })

    // With nothing installed, a failed rename is a failed copy, and the staged copy goes.
    let freshRenameFails = FakeMoveSystem([Self.downloaded]) { $0.renameFails = true }
    #expect(moved(freshRenameFails).outcome == .failed(.copyFailed))
    #expect(!freshRenameFails.exists("/Applications/.Example.app.moving.42"))

    // Nothing can open the moved copy: this copy stays, to be quit and opened again by hand.
    let openFails = FakeMoveSystem([Self.downloaded]) { $0.openFails = true }
    #expect(moved(openFails).outcome == .failed(.openFailed))
    #expect(openFails.exists(Self.shared) && openFails.exists(Self.downloaded))
  }

  @Test func aFailedTrashIsNotedAndTheReplacedCopyRemoved() {
    let system = FakeMoveSystem([Self.downloaded, Self.shared]) { $0.trashFails = true }
    let (outcome, notes) = moved(system)
    #expect(outcome == .moved(app: Self.shared))
    #expect(system.steps.contains("rm /Applications/.Example.app.replaced.42"))
    #expect(
      notes == [
        .stepFailed(
          path: "/Applications/.Example.app.replaced.42", error: .init(reason: "refused")),
        .stepFailed(path: Self.downloaded, error: .init(reason: "refused")),
      ])
  }

  @Test func aLeftoverStagedCopyIsRemovedFirst() {
    let system = FakeMoveSystem([Self.downloaded, "/Applications/.Example.app.moving.42"])
    #expect(moved(system).outcome == .moved(app: Self.shared))
    #expect(system.steps.first == "rm /Applications/.Example.app.moving.42")
  }

  @Test func aTranslocatedCopyOpenedFromItsPlaceOnlyLosesItsQuarantineAttribute() {
    let system = FakeMoveSystem([Self.shared]) { $0.quarantined = [Self.shared] }
    #expect(moved(system, bundle: Self.shared).outcome == .moved(app: Self.shared))
    #expect(
      system.steps == [
        "spctl \(Self.shared)", "unquarantine \(Self.shared)", "open after 42 \(Self.shared)",
      ])
  }

  @Test func versionsCompareByReleaseThenBuild() {
    let parse = { (short: String, build: String?) in BundleVersion(short: short, build: build) }
    #expect(parse("0.10.0", "1") == version([0, 10, 0], 1))
    #expect(version([0, 10, 0], 1) > version([0, 9, 9], 900))
    #expect(version([0, 10, 0], 1001) > version([0, 10, 0], 1000))
    #expect(version([1, 0], 5) < version([1, 0, 0], 1), "a shorter release comes first")
    #expect(parse(" 0.10.0 ", nil) == version([0, 10, 0], 0))
    #expect(parse("0.10.0", "not a number") == version([0, 10, 0], 0))
    #expect(parse("2", " 7 ") == version([2], 7))
    #expect(parse("0.10.beta", "1") == nil)
    #expect(parse("1..0", nil) == nil)
  }
}
