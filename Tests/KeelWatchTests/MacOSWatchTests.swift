import Dispatch
import Foundation
import Synchronization
import Testing

@testable import KeelWatch

/// Whether the opt-in macOS suites run (`make test-macos`).
let macOSTestsEnabled = ProcessInfo.processInfo.environment["KEEL_MACOS_TESTS"] == "1"

/// A source that relays a real stream's batches, adding `flags` to every event of the first batch
/// it relays, and counts the streams it started.
private final class Relay: WatchEventSource {
  private let inner = FSEventSource()
  private let flags: WatchEventFlags
  private let added = Atomic(false)
  let started = Atomic(0)

  init(adding flags: WatchEventFlags = []) { self.flags = flags }

  func start(
    paths: [String], latency: Duration, deliver: @escaping @Sendable ([WatchEvent]) -> Void
  ) throws(WatchError) -> any WatchStream {
    started.add(1, ordering: .relaxed)
    return try inner.start(paths: paths, latency: latency) { [self] events in
      let first = !added.exchange(true, ordering: .relaxed)
      deliver(
        first ? events.map { WatchEvent(path: $0.path, flags: $0.flags.union(flags)) } : events)
    }
  }
}

/// Real FSEvents streams over a temporary folder, timed by a real dispatch queue. Each waits for
/// what it expects within a bound no healthy run reaches.
@Suite(.serialized, .enabled(if: macOSTestsEnabled))
struct MacOSWatchTests {
  private func watcher(
    _ root: String, source: any WatchEventSource, reconciles: Reconciles
  ) -> Watcher {
    Watcher(
      paths: [root], latency: .milliseconds(50),
      debounce: Debounce(quiet: .milliseconds(50), longest: .milliseconds(500)), source: source,
      reconcile: { reconciles.record($0) })
  }

  private func names(_ scope: WatchScope, _ path: String) -> Bool {
    if case .below(let paths) = scope { return paths.contains(path) }
    return false
  }

  @Test func aWriteAndARenameAreReconciledBelowTheirFolder() throws {
    let scratch = try Scratch()
    try scratch.folder("root/notes")
    let root = scratch.path("root")
    let reconciles = Reconciles()
    let watcher = watcher(root, source: FSEventSource(), reconciles: reconciles)
    watcher.start()
    defer { watcher.stop() }
    #expect(watcher.streamFailure == nil)

    try scratch.write("root/notes/one.md", "one")
    #expect(reconciles.wait { names($0, root + "/notes") }, "a write")
    let seen = reconciles.all.count
    try FileManager.default.moveItem(
      atPath: scratch.path("root/notes/one.md"), toPath: scratch.path("root/notes/two.md"))
    #expect(
      reconciles.wait { _ in reconciles.all.count > seen }
        && reconciles.all.dropFirst(seen).contains { names($0, root + "/notes") }, "a rename")
  }

  @Test func aMovedRootIsWatchedAgainAndReadWhole() throws {
    let scratch = try Scratch()
    try scratch.folder("root")
    let relay = Relay()
    let reconciles = Reconciles()
    let watcher = watcher(scratch.path("root"), source: relay, reconciles: reconciles)
    watcher.start()
    defer { watcher.stop() }
    try FileManager.default.moveItem(atPath: scratch.path("root"), toPath: scratch.path("moved"))
    #expect(reconciles.wait { $0 == .everything })
    #expect(relay.started.load(ordering: .relaxed) >= 2)
  }

  @Test func droppedEventsReadEverything() throws {
    let scratch = try Scratch()
    try scratch.folder("root/notes")
    let reconciles = Reconciles()
    let watcher = watcher(
      scratch.path("root"), source: Relay(adding: .kernelDropped), reconciles: reconciles)
    watcher.start()
    defer { watcher.stop() }
    try scratch.write("root/notes/one.md", "one")
    #expect(reconciles.wait { $0 == .everything })
  }

  @Test func aStreamStoppedFromItsOwnDeliveryDeliversNothingMore() throws {
    let scratch = try Scratch()
    try scratch.folder("root")
    let batches = Log<Int>()
    let held = Mutex<(any WatchStream)?>(nil)
    let first = DispatchSemaphore(value: 0)
    let stream = try FSEventSource().start(
      paths: [scratch.path("root")], latency: .milliseconds(20)
    ) { events in
      batches.append(events.count)
      held.withLock { $0 }?.stop()
      first.signal()
    }
    held.withLock { $0 = stream }
    try scratch.write("root/one.md", "one")
    #expect(first.wait(timeout: .now() + .seconds(10)) == .success)
    try scratch.write("root/two.md", "two")
    #expect(first.wait(timeout: .now() + .milliseconds(500)) == .timedOut)
    #expect(batches.all.count == 1)
    stream.stop()
  }

  @Test func theDispatchSchedulerRunsWorkInOrderUnlessCancelled() {
    let scheduler = DispatchWatchScheduler()
    let ran = Log<String>()
    let done = DispatchSemaphore(value: 0)
    let cancelled = scheduler.schedule(after: .milliseconds(30)) { ran.append("cancelled") }
    _ = scheduler.schedule(after: .milliseconds(20)) { ran.append("first") }
    _ = scheduler.schedule(after: .milliseconds(60)) {
      ran.append("last")
      done.signal()
    }
    cancelled.cancel()
    #expect(done.wait(timeout: .now() + .seconds(10)) == .success)
    #expect(ran.all == ["first", "last"])
  }
}
