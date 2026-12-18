import KeelWatch
import Testing

struct FlagTableTests {
  @Test func theFlagsHoldFSEventsValues() {
    #expect(WatchEventFlags.mustScanSubdirectories.rawValue == 0x01)
    #expect(WatchEventFlags.userDropped.rawValue == 0x02)
    #expect(WatchEventFlags.kernelDropped.rawValue == 0x04)
    #expect(WatchEventFlags.eventIdentifiersWrapped.rawValue == 0x08)
    #expect(WatchEventFlags.rootChanged.rawValue == 0x20)
    #expect(WatchEventFlags.mount.rawValue == 0x40)
    #expect(WatchEventFlags.unmount.rawValue == 0x80)
  }

  @Test(arguments: [
    WatchEventFlags.mustScanSubdirectories, .userDropped, .kernelDropped, .eventIdentifiersWrapped,
  ])
  func eachLossReadsEverything(flags: WatchEventFlags) {
    #expect(WatchChange(WatchEvent(path: "/r/a/", flags: flags)) == .lost)
  }

  @Test(arguments: [WatchEventFlags.rootChanged, .mount, .unmount])
  func eachMoveWatchesAgain(flags: WatchEventFlags) {
    #expect(WatchChange(WatchEvent(path: "/r", flags: flags)) == .moved)
  }

  @Test func aMoveOutranksALoss() {
    let flags: WatchEventFlags = [.rootChanged, .kernelDropped]
    #expect(WatchChange(WatchEvent(path: "/r", flags: flags)) == .moved)
  }

  /// No flag, the end of history, and the item flags of a file-events stream (created, renamed,
  /// modified, a file) change only the path the event names.
  @Test(arguments: [UInt32(0), 0x10, 0x100, 0x800, 0x1000, 0x10000])
  func everyOtherFlagIsAChangeAtThePath(raw: UInt32) {
    let flags = WatchEventFlags(rawValue: raw)
    #expect(WatchChange(WatchEvent(path: "/r/a/", flags: flags)) == .at("/r/a/"))
  }
}
