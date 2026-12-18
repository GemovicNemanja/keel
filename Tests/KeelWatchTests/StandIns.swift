import Foundation
import Synchronization

@testable import KeelWatch

/// A scheduler whose clock moves only when a test advances it, running each timer that falls due,
/// in deadline order and at its deadline, on the test's own thread.
final class ManualScheduler: WatchScheduler {
  private struct Entry {
    let deadline: Duration
    let order: Int
    let timer: ManualTimer
    let work: @Sendable () -> Void
  }

  private struct State {
    var now = Duration.zero
    var made = 0
    var entries: [Entry] = []
  }

  private let state = Mutex(State())

  func now() -> Duration { state.withLock { $0.now } }

  func schedule(after delay: Duration, _ work: @escaping @Sendable () -> Void) -> any WatchTimer {
    let timer = ManualTimer()
    state.withLock { state in
      state.made += 1
      state.entries.append(
        Entry(deadline: state.now + delay, order: state.made, timer: timer, work: work))
    }
    return timer
  }

  /// The deadlines of the timers still waiting, cancelled ones left out.
  var waiting: [Duration] {
    state.withLock { $0.entries.filter { !$0.timer.isCancelled }.map(\.deadline).sorted() }
  }

  /// Moves the clock `step` forward, running every timer that falls due on the way.
  func advance(by step: Duration) {
    let target = state.withLock { $0.now + step }
    while true {
      let next: Entry? = state.withLock { state in
        let due = state.entries.enumerated()
          .filter { $0.element.deadline <= target }
          .min { ($0.element.deadline, $0.element.order) < ($1.element.deadline, $1.element.order) }
        guard let due else {
          state.now = target
          return nil
        }
        state.entries.remove(at: due.offset)
        state.now = due.element.deadline
        return due.element
      }
      guard let next else { return }
      if !next.timer.isCancelled { next.work() }
    }
  }
}

final class ManualTimer: WatchTimer {
  private let cancelled = Atomic(false)

  var isCancelled: Bool { cancelled.load(ordering: .acquiring) }

  func cancel() { cancelled.store(true, ordering: .releasing) }
}

/// A source whose streams deliver only what a test sends them.
final class StandInSource: WatchEventSource {
  private let state = Mutex((streams: [StandInStream](), refusing: false))

  func start(
    paths: [String], latency: Duration, deliver: @escaping @Sendable ([WatchEvent]) -> Void
  ) throws(WatchError) -> any WatchStream {
    let refusing = state.withLock { $0.refusing }
    if refusing { throw .notStarted }
    let stream = StandInStream(paths: paths, latency: latency, deliver: deliver)
    state.withLock { $0.streams.append(stream) }
    return stream
  }

  /// Every stream started, oldest first.
  var streams: [StandInStream] { state.withLock { $0.streams } }

  /// Makes every later start fail, or succeed again.
  func refuse(_ refusing: Bool) { state.withLock { $0.refusing = refusing } }
}

final class StandInStream: WatchStream {
  let paths: [String]
  let latency: Duration
  private let deliver: @Sendable ([WatchEvent]) -> Void
  private let stopped = Atomic(false)

  init(paths: [String], latency: Duration, deliver: @escaping @Sendable ([WatchEvent]) -> Void) {
    self.paths = paths
    self.latency = latency
    self.deliver = deliver
  }

  var isStopped: Bool { stopped.load(ordering: .acquiring) }

  func stop() { stopped.store(true, ordering: .releasing) }

  /// Delivers a batch, as a running stream would.
  func send(_ events: [WatchEvent]) {
    if !isStopped { deliver(events) }
  }

  /// Delivers a batch even after the stream stopped, as a platform thread already under way may.
  func sendLate(_ events: [WatchEvent]) { deliver(events) }
}

/// Every scope a watcher handed to its reconcile, in order.
final class Reconciles: Sendable {
  private let scopes = Mutex<[WatchScope]>([])
  private let signal = DispatchSemaphore(value: 0)

  func record(_ scope: WatchScope) {
    scopes.withLock { $0.append(scope) }
    signal.signal()
  }

  var all: [WatchScope] { scopes.withLock { $0 } }

  /// Waits, at most `limit` for each, until a reconcile satisfies `wanted`; for suites that run
  /// on real time.
  func wait(limit: Duration = .seconds(10), until wanted: (WatchScope) -> Bool) -> Bool {
    while !all.contains(where: wanted) {
      if signal.wait(timeout: .now() + DispatchWatchScheduler.interval(limit)) == .timedOut {
        return all.contains(where: wanted)
      }
    }
    return true
  }
}

/// Values a test's closures append, in order.
final class Log<Value: Sendable>: Sendable {
  private let values = Mutex<[Value]>([])

  func append(_ value: Value) { values.withLock { $0.append(value) } }

  var all: [Value] { values.withLock { $0 } }
}

/// An event at `path` with `flags`.
func event(_ path: String, _ flags: WatchEventFlags = []) -> WatchEvent {
  WatchEvent(path: path, flags: flags)
}

/// A scope below `paths`.
func below(_ paths: String...) -> WatchScope { .below(Set(paths)) }

/// A unique folder under the temporary directory, removed when the test is done with it.
final class Scratch {
  let base: URL

  init() throws {
    base = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-watch-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: base) }

  /// The path of `relative` below the base folder, spelled as the temporary directory is.
  func path(_ relative: String) -> String { base.appendingPathComponent(relative).path }

  /// Makes the folder `relative` and the folders above it.
  func folder(_ relative: String) throws {
    try FileManager.default.createDirectory(
      atPath: path(relative), withIntermediateDirectories: true)
  }

  /// Writes `text` to the file `relative`.
  func write(_ relative: String, _ text: String) throws {
    try Data(text.utf8).write(to: URL(fileURLWithPath: path(relative)))
  }
}
