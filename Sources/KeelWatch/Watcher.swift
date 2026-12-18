import Synchronization

/// Watches folders and calls a reconcile once each burst of changes is over. Lost or coalesced
/// events read everything again; a watched path that appears, moves or goes away, a volume
/// mounted or unmounted below one, and a wake from sleep watch the paths again and read
/// everything. Because FSEvents can lose a change under heavy load without saying so, a check the
/// app supplies runs at a fixed interval, and what it finds is reconciled as an event's change is;
/// the stream is started again at each check while it is down, and everything is read once it runs.
///
/// Every reconcile and check runs on the scheduler, one at a time. `isRelevant` runs on the
/// stream's queue, or for a check's changes on the scheduler, for each changed path at or below a
/// watched path, so it must be quick.
public final class Watcher: Sendable {
  private struct State {
    var started = false
    var stopped = false
    var roots: Roots
    var stream: (any WatchStream)?
    var failure: WatchError?
    var pending = Pending()
    var settling: (any WatchTimer)?
    var checking: (any WatchTimer)?
  }

  private let paths: [String]
  private let latency: Duration
  private let debounce: Debounce
  private let checkInterval: Duration
  private let source: any WatchEventSource
  private let scheduler: any WatchScheduler
  private let isRelevant: @Sendable (String) -> Bool
  private let check: @Sendable () -> [WatchChange]
  private let reconcile: @Sendable (WatchScope) -> Void
  private let state: Mutex<State>

  /// A watcher of the absolute folder `paths` and everything below them. `latency` is the
  /// stream's own gathering, `debounce` the burst's, and `checkInterval` how often `check` runs
  /// (`check` names what changed without an event saying so, in the spelling of `paths`).
  /// `isRelevant` drops a changed path that cannot change what a reconcile finds. `reconcile`
  /// receives each burst's scope, its paths spelled as `paths` are. Nothing runs before `start()`.
  public init(
    paths: [String], latency: Duration = .milliseconds(100), debounce: Debounce = .standard,
    checkInterval: Duration = .seconds(30), source: any WatchEventSource = FSEventSource(),
    scheduler: any WatchScheduler = DispatchWatchScheduler(),
    isRelevant: @escaping @Sendable (String) -> Bool = { _ in true },
    check: @escaping @Sendable () -> [WatchChange] = { [] },
    reconcile: @escaping @Sendable (WatchScope) -> Void
  ) {
    self.paths = paths
    self.latency = latency
    self.debounce = debounce
    self.checkInterval = checkInterval
    self.source = source
    self.scheduler = scheduler
    self.isRelevant = isRelevant
    self.check = check
    self.reconcile = reconcile
    state = Mutex(State(roots: Roots(paths)))
  }

  deinit { stop() }

  /// Why the stream is not running, nil while it is. The watcher still checks at its interval and
  /// reconciles after a wake, and starts the stream again at each check, reading everything once it
  /// runs.
  public var streamFailure: WatchError? { state.withLock { $0.failure } }

  /// Starts the stream and the checks. Starting again, or after `stop()`, does nothing.
  public func start() {
    let starting = state.withLock { state in
      defer { state.started = true }
      return !state.started && !state.stopped
    }
    guard starting else { return }
    restartStream()
    state.withLock { scheduleCheck(&$0) }
  }

  /// The wake hook the app calls when the Mac wakes from sleep: the paths are watched again and
  /// everything is reconciled, after the debounce.
  public func woke() {
    note([.moved], roots: state.withLock { $0.roots })
  }

  /// Stops the stream and the timers for good. A reconcile or check already running finishes.
  public func stop() {
    let (stream, timers) = state.withLock { state in
      state.stopped = true
      defer { (state.stream, state.settling, state.checking) = (nil, nil, nil) }
      return (state.stream, [state.settling, state.checking])
    }
    for timer in timers { timer?.cancel() }
    stream?.stop()
  }

  /// The reconcile `changes` call for, against `roots`; nil when none counts.
  func due(for changes: [WatchChange], roots: Roots) -> Due? {
    var due: Due?
    for change in changes {
      let next: Due
      switch change {
      case .lost: next = Due(rearm: false, scope: .everything)
      case .moved: next = Due(rearm: true, scope: .everything)
      case .at(let path):
        switch roots.place(path) {
        case .under(let path):
          guard isRelevant(path) else { continue }
          next = Due(rearm: false, scope: .below([path]))
        case .above(let watched): next = Due(rearm: false, scope: .below(Set(watched)))
        case .outside: next = Due(rearm: false, scope: .everything)
        }
      }
      due = due.map { $0.merged(with: next) } ?? next
    }
    return due
  }

  private func note(_ changes: [WatchChange], roots: Roots) {
    guard let due = due(for: changes, roots: roots) else { return }
    let now = scheduler.now()
    state.withLock { state in
      guard state.started && !state.stopped else { return }
      state.pending.mark(due, at: now)
      if state.settling == nil {
        let wait = state.pending.remaining(debounce, now: now) ?? .zero
        state.settling = scheduler.schedule(after: wait) { [weak self] in self?.settle() }
      }
    }
  }

  /// Reconciles the burst once it is over, or waits out the rest of it.
  private func settle() {
    let now = scheduler.now()
    let taken: Due? = state.withLock { state in
      state.settling = nil
      guard !state.stopped else { return nil }
      if let wait = state.pending.remaining(debounce, now: now) {
        state.settling = scheduler.schedule(after: wait) { [weak self] in self?.settle() }
        return nil
      }
      return state.pending.take()
    }
    guard let taken else { return }
    if taken.rearm { restartStream() }
    if state.withLock({ !$0.stopped }) { reconcile(taken.scope) }
  }

  private func runCheck() {
    var changes = check()
    let down = state.withLock { state in
      if !state.stopped { scheduleCheck(&state) }
      return !state.stopped && state.stream == nil
    }
    // Nothing was watched while the stream was down, so what changed meanwhile is unknown.
    if down && restartStream() { changes.append(.lost) }
    note(changes, roots: state.withLock { $0.roots })
  }

  private func scheduleCheck(_ state: inout State) {
    state.checking = scheduler.schedule(after: checkInterval) { [weak self] in self?.runCheck() }
  }

  /// Stops the current stream and starts one over the paths as they resolve now; whether it runs.
  @discardableResult
  private func restartStream() -> Bool {
    state.withLock { state in
      defer { state.stream = nil }
      return state.stream
    }?.stop()
    let roots = Roots(paths)
    let deliver: @Sendable ([WatchEvent]) -> Void = { [weak self] events in
      self?.note(events.map(WatchChange.init), roots: roots)
    }
    let started: Result<any WatchStream, WatchError>
    do throws(WatchError) {
      started = .success(
        try source.start(paths: roots.resolved, latency: latency, deliver: deliver))
    } catch {
      started = .failure(error)
    }
    let (running, replaced) = state.withLock { state -> (Bool, (any WatchStream)?) in
      state.roots = roots
      switch started {
      case .success(let stream):
        guard !state.stopped else { return (false, stream) }
        defer { (state.stream, state.failure) = (stream, nil) }
        return (true, state.stream)
      case .failure(let error):
        state.failure = error
        return (false, nil)
      }
    }
    replaced?.stop()
    return running
  }
}
