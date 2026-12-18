import Synchronization
import Testing

@testable import KeelWatch

/// A watcher over `/w/a` and `/w/b`, folders that do not exist, so they resolve to themselves,
/// with a stand-in stream and a clock the test moves.
private struct Rig {
  let source = StandInSource()
  let scheduler = ManualScheduler()
  let reconciles = Reconciles()
  let checks = Checks()
  let watcher: Watcher

  init(isRelevant: @escaping @Sendable (String) -> Bool = { _ in true }) {
    let (reconciles, checks) = (reconciles, checks)
    watcher = Watcher(
      paths: ["/w/a", "/w/b"], source: source, scheduler: scheduler, isRelevant: isRelevant,
      check: { checks.run() }, reconcile: { reconciles.record($0) })
  }

  var stream: StandInStream? { source.streams.last }

  func send(_ events: WatchEvent...) { stream?.send(events) }

  func advance(_ milliseconds: Int64) { scheduler.advance(by: .milliseconds(milliseconds)) }
}

/// The check a rig's watcher runs: it counts its runs and reports what a test queued.
private final class Checks: Sendable {
  private let state = Mutex((runs: 0, next: [WatchChange]()))

  func run() -> [WatchChange] {
    state.withLock { state in
      state.runs += 1
      defer { state.next = [] }
      return state.next
    }
  }

  var runs: Int { state.withLock { $0.runs } }

  func report(_ changes: [WatchChange]) { state.withLock { $0.next = changes } }
}

struct WatcherTests {
  @Test func nothingRunsBeforeTheStartAndAStartHappensOnce() {
    let rig = Rig()
    #expect(rig.source.streams.isEmpty)
    #expect(rig.scheduler.waiting.isEmpty)
    rig.watcher.start()
    rig.watcher.start()
    #expect(rig.source.streams.count == 1)
    #expect(rig.stream?.paths == ["/w/a", "/w/b"])
    #expect(rig.stream?.latency == .milliseconds(100))
    #expect(rig.scheduler.waiting == [.seconds(30)], "the first check")
    #expect(rig.watcher.streamFailure == nil)
  }

  @Test func aBurstIsReconciledOnceAfterItsQuietPeriod() {
    let rig = Rig()
    rig.watcher.start()
    rig.send(event("/w/a/x/"))
    rig.advance(100)
    rig.send(event("/w/a/y/"), event("/w/a/x/"))
    rig.advance(299)
    #expect(rig.reconciles.all.isEmpty)
    rig.advance(1)
    #expect(rig.reconciles.all == [below("/w/a/x", "/w/a/y")])
    rig.advance(5_000)
    #expect(rig.reconciles.all.count == 1)
    #expect(rig.source.streams.count == 1, "a change watches nothing again")
  }

  @Test func aFolderThatNeverStopsChangingIsReconciledWithinTheLongestGathering() {
    let rig = Rig()
    rig.watcher.start()
    for _ in 0..<15 {
      rig.send(event("/w/b/busy/"))
      rig.advance(200)
    }
    #expect(rig.reconciles.all == [below("/w/b/busy")], "due 2 s after the first change")
    rig.advance(100)
    #expect(rig.reconciles.all.count == 2, "the next burst is due 300 ms after its last change")
  }

  @Test func lostEventsReadEverythingWithoutWatchingAgain() {
    let rig = Rig()
    rig.watcher.start()
    rig.send(event("/w/a/x/"), event("/w/a/", .kernelDropped))
    rig.advance(300)
    #expect(rig.reconciles.all == [.everything])
    #expect(rig.source.streams.count == 1)
  }

  @Test func aMovedPathIsWatchedAgainBeforeEverythingIsRead() {
    let rig = Rig()
    let source = rig.source
    let streamsAtReconcile = Log<Int>()
    let watcher = Watcher(
      paths: ["/w/a"], source: source, scheduler: rig.scheduler,
      reconcile: { _ in streamsAtReconcile.append(source.streams.count) })
    watcher.start()
    let first = source.streams.last
    first?.send([event("/w/a", .rootChanged)])
    rig.advance(300)
    #expect(streamsAtReconcile.all == [2])
    #expect(first?.isStopped == true)
    #expect(source.streams.last?.isStopped == false)
    #expect(source.streams.last?.paths == ["/w/a"])
  }

  @Test func aChangeThatCannotMatterIsDropped() {
    let rig = Rig(isRelevant: { !$0.hasSuffix("/.git") })
    rig.watcher.start()
    rig.send(event("/w/a/.git/"))
    #expect(rig.scheduler.waiting == [.seconds(30)], "no reconcile is waited for")
    rig.send(event("/w/a/.git/"), event("/w/b/notes/"))
    rig.advance(300)
    #expect(rig.reconciles.all == [below("/w/b/notes")])
  }

  @Test func aPathAboveTheWatchedOnesReadsThemAndOneUnderNoneReadsEverything() {
    let rig = Rig(isRelevant: { _ in false })
    rig.watcher.start()
    rig.send(event("/w/"))
    rig.advance(300)
    rig.send(event("/w/ab/"))
    rig.advance(300)
    #expect(rig.reconciles.all == [below("/w/a", "/w/b"), .everything])
  }

  @Test func aCheckFindsWhatNoEventReported() {
    let rig = Rig()
    rig.watcher.start()
    rig.checks.report([.at("/w/a/quiet")])
    rig.advance(30_000)
    #expect(rig.checks.runs == 1)
    #expect(rig.reconciles.all.isEmpty, "the check's change is debounced as an event's is")
    rig.advance(300)
    #expect(rig.reconciles.all == [below("/w/a/quiet")])
    rig.advance(29_700)
    #expect(rig.checks.runs == 2)
    rig.advance(1_000)
    #expect(rig.reconciles.all.count == 1, "a check that finds nothing reconciles nothing")
  }

  @Test func aStreamThatFailsIsStartedAgainAtTheNextCheckAndThenReadsEverything() {
    let rig = Rig()
    rig.source.refuse(true)
    rig.watcher.start()
    #expect(rig.watcher.streamFailure == .notStarted)
    #expect(rig.source.streams.isEmpty)
    rig.checks.report([.at("/w/b/missed")])
    rig.advance(30_300)
    #expect(rig.reconciles.all == [below("/w/b/missed")], "checks run without a stream")
    rig.advance(30_000)
    #expect(rig.reconciles.all.count == 1, "a start that fails again reads nothing more")
    rig.source.refuse(false)
    rig.advance(29_700)
    #expect(rig.watcher.streamFailure == nil)
    #expect(rig.source.streams.count == 1)
    rig.advance(300)
    #expect(rig.reconciles.all.last == .everything, "what changed while it was down is unknown")
    rig.advance(30_000)
    #expect(rig.source.streams.count == 1, "a running stream is left alone")
    #expect(rig.reconciles.all.count == 2)
  }

  @Test func aWakeWatchesAgainAndReadsEverything() {
    let rig = Rig()
    rig.watcher.woke()
    rig.advance(1_000)
    #expect(rig.reconciles.all.isEmpty, "nothing before the start")
    rig.watcher.start()
    rig.watcher.woke()
    rig.advance(300)
    #expect(rig.reconciles.all == [.everything])
    #expect(rig.source.streams.count == 2)
    #expect(rig.source.streams.first?.isStopped == true)
  }

  @Test func aStoppedWatcherDoesNothingMore() {
    let rig = Rig()
    rig.watcher.start()
    let stream = rig.stream
    rig.send(event("/w/a/x/"))
    rig.watcher.stop()
    #expect(stream?.isStopped == true)
    #expect(rig.scheduler.waiting.isEmpty, "every timer is cancelled")
    stream?.sendLate([event("/w/a/y/")])
    rig.watcher.woke()
    rig.watcher.start()
    rig.advance(60_000)
    #expect(rig.reconciles.all.isEmpty)
    #expect(rig.checks.runs == 0)
    #expect(rig.source.streams.count == 1)
  }

  @Test func aWatcherThatGoesStopsItsStreamAndALateBatchReachesNothing() {
    let source = StandInSource()
    let scheduler = ManualScheduler()
    let reconciles = Reconciles()
    do {
      let watcher = Watcher(
        paths: ["/w/a"], source: source, scheduler: scheduler, reconcile: { reconciles.record($0) })
      watcher.start()
      source.streams.last?.send([event("/w/a/x/")])
    }
    #expect(source.streams.last?.isStopped == true)
    source.streams.last?.sendLate([event("/w/a/y/")])
    scheduler.advance(by: .seconds(60))
    #expect(reconciles.all.isEmpty)
  }

  @Test func aDebounceWithNoQuietStillReconciles() {
    let source = StandInSource()
    let scheduler = ManualScheduler()
    let reconciles = Reconciles()
    let watcher = Watcher(
      paths: ["/w/a"], debounce: Debounce(quiet: .zero, longest: .zero), source: source,
      scheduler: scheduler, reconcile: { reconciles.record($0) })
    watcher.start()
    source.streams.last?.send([event("/w/a/x/")])
    #expect(scheduler.waiting.first == .zero)
    scheduler.advance(by: .zero)
    #expect(reconciles.all == [below("/w/a/x")])
  }
}
