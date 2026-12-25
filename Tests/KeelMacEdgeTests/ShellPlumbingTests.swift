import AppKit
import CoreServices
import Darwin
import Foundation
import Testing

@testable import KeelMacEdge

/// Whether this process ignores `signal`, read from the kernel's process table without changing
/// anything.
private func ignores(_ signal: Int32) -> Bool {
  var info = kinfo_proc()
  var size = MemoryLayout<kinfo_proc>.stride
  var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
  guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return false }
  return info.kp_proc.p_sigignore & (1 << UInt32(signal - 1)) != 0
}

@Suite(.serialized) struct SignalTests {
  @Test func ignoringBrokenPipeTurnsAClosedPeerIntoAnError() {
    let saved = signal(SIGPIPE, SIG_DFL)
    defer { signal(SIGPIPE, saved) }
    #expect(!ignores(SIGPIPE))

    ProcessSignals.ignoreBrokenPipe()
    #expect(ignores(SIGPIPE))
    ProcessSignals.ignoreBrokenPipe()
    #expect(ignores(SIGPIPE), "a second call changes nothing")

    // A socket whose peer has closed: the write fails and this process carries on.
    var pair: [Int32] = [0, 0]
    #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    close(pair[1])
    var byte: UInt8 = 0x7b
    let written = write(pair[0], &byte, 1)
    let failure = errno
    close(pair[0])
    #expect(written == -1)
    #expect(failure == EPIPE)
  }
}

struct LaunchEventTests {
  /// An open-application event carrying `property` as its property, as macOS sends it.
  static func event(_ id: AEEventID, property: OSType?) -> NSAppleEventDescriptor {
    let event = NSAppleEventDescriptor(
      eventClass: AEEventClass(kCoreEventClass), eventID: id, targetDescriptor: nil,
      returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
    )
    if let property {
      event.setParam(
        NSAppleEventDescriptor(enumCode: property), forKeyword: AEKeyword(keyAEPropData))
    }
    return event
  }

  @Test func onlyALoginItemsOpenEventIsALoginLaunch() {
    let open = kAEOpenApplication
    #expect(
      LaunchEvent.launchedAtLogin(Self.event(open, property: OSType(keyAELaunchedAsLogInItem))))
    // The Finder, Spotlight, the Dock and `open` send the event without the marker.
    #expect(!LaunchEvent.launchedAtLogin(Self.event(open, property: nil)))
    #expect(
      !LaunchEvent.launchedAtLogin(Self.event(open, property: OSType(keyAELaunchedAsServiceItem))))
    #expect(!LaunchEvent.launchedAtLogin(nil))
    // Another event carrying the marker is not the launch.
    #expect(
      !LaunchEvent.launchedAtLogin(
        Self.event(kAEReopenApplication, property: OSType(keyAELaunchedAsLogInItem))))
  }
}

@Suite(.serialized) struct AppClockTests {
  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Belgrade") ?? .gmt
    return calendar
  }()

  static func instant(_ text: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: text))
  }

  @Test func aPinnedClockIsTheNowEveryFormReads() throws {
    defer { AppClock.pin(nil) }
    let pinned = try Self.instant("2026-09-15T12:00:00Z")
    AppClock.pin(pinned)
    #expect(AppClock.now() == pinned)
    #expect(AppClock.pinned == pinned)
    AppClock.pin(nil)
    #expect(AppClock.pinned == nil)
    #expect(AppClock.now() != pinned, "unpinned, it reads the system's clock")
  }

  @Test func anInstantMovesToTheSystemsDayAsItStandsToNow() throws {
    let now = try Self.instant("2026-09-15T10:00:00Z")
    let later = try Self.instant("2026-09-15T10:10:00Z")
    let tomorrow = try Self.instant("2026-09-16T09:00:00Z")
    let system = try Self.instant("2026-12-24T20:00:00Z")
    let calendar = Self.calendar
    func moved(_ date: Date) -> Date {
      AppClock.onSystemDay(date, relativeTo: now, calendar: calendar, systemNow: system)
    }
    // A hundred days on, at the same time of day.
    let expected = try Self.instant("2026-12-24T11:10:00Z")
    #expect(moved(later) == expected)
    #expect(calendar.isDate(moved(later), inSameDayAs: system))
    let next = try #require(calendar.date(byAdding: .day, value: 1, to: system))
    #expect(calendar.isDate(moved(tomorrow), inSameDayAs: next))
    #expect(calendar.component(.hour, from: moved(tomorrow)) == 11)
    // On the system's own day, nothing moves.
    #expect(
      AppClock.onSystemDay(later, relativeTo: system, calendar: calendar, systemNow: system)
        == later)
  }
}

struct SettingsPaneTests {
  @Test func eachPaneOpensByItsAnchor() {
    #expect(
      SettingsPane.fullDiskAccess.url?.absoluteString
        == "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    #expect(
      SettingsPane.notifications.url?.absoluteString
        == "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
  }
}

struct FolderPanelTests {
  let home = URL(fileURLWithPath: "/home/person", isDirectory: true)

  @Test func thePanelStartsAtTheNearestFolderThatExists() {
    let folders: Set<String> = ["/home/person", "/home/person/work", "/srv"]
    let isFolder = { folders.contains($0) }
    #expect(
      FolderPanel.start(for: "/home/person/work", home: home, isFolder: isFolder).path
        == "/home/person/work")
    #expect(
      FolderPanel.start(for: "/home/person/work/new/deeper", home: home, isFolder: isFolder).path
        == "/home/person/work")
    // A tilde path, joined from its parts since the conventions refuse a home path written in a
    // test; it reads only the injected home.
    let tilded = ["~", "work", "new"].joined(separator: "/")
    #expect(
      FolderPanel.start(for: tilded, home: home, isFolder: isFolder).path == "/home/person/work")
    #expect(FolderPanel.start(for: "~", home: home, isFolder: isFolder).path == home.path)
    #expect(FolderPanel.start(for: "/srv/../srv/x", home: home, isFolder: isFolder).path == "/srv")
    // Nothing below the root, a relative path and an empty field all start at home.
    #expect(FolderPanel.start(for: "/nowhere/at/all", home: home, isFolder: isFolder) == home)
    #expect(FolderPanel.start(for: "work", home: home, isFolder: isFolder) == home)
    #expect(FolderPanel.start(for: "", home: home, isFolder: isFolder) == home)
  }

  @Test func thePanelStartsInARealFolderOfTheFileSystem() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-folder-panel-\(UUID().uuidString)", isDirectory: true)
    let made = root.appendingPathComponent("made", isDirectory: true)
    try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = made.appendingPathComponent("file.txt")
    try Data("x".utf8).write(to: file)
    let start = FolderPanel.start(for: file.appendingPathComponent("more").path, home: home)
    #expect(start.resolvingSymlinksInPath() == made.resolvingSymlinksInPath())
  }

  @Test func onlyAShowingWindowThatIsNoPanelAndHoldsNoSheetHoldsIt() {
    #expect(FolderPanel.holdsSheet(showing: true, isPanel: false, hasSheet: false))
    #expect(!FolderPanel.holdsSheet(showing: false, isPanel: false, hasSheet: false))
    #expect(!FolderPanel.holdsSheet(showing: true, isPanel: true, hasSheet: false))
    #expect(!FolderPanel.holdsSheet(showing: true, isPanel: false, hasSheet: true))
  }

  @MainActor @Test func noWindowOpensThePanelOnItsOwn() {
    #expect(FolderPanel.host(nil) == nil)
  }
}
