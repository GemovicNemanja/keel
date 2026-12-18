import Dispatch
import Synchronization

/// What times a watcher: a monotonic clock and one-shot timers. A test substitutes one it advances
/// by hand, so no test waits for real time to pass.
public protocol WatchScheduler: Sendable {
  /// How long since this scheduler's own starting point, on a clock that never goes back.
  func now() -> Duration

  /// Runs `work` once, `delay` from now, one work at a time with every other work this scheduler
  /// runs, unless the returned timer is cancelled first. It must not run `work` before returning.
  func schedule(after delay: Duration, _ work: @escaping @Sendable () -> Void) -> any WatchTimer
}

/// A timer a scheduler returned.
public protocol WatchTimer: Sendable {
  /// Keeps the timer's work from running, when it has not started yet.
  func cancel()
}

/// The scheduler a watcher uses unless it is given another: a serial dispatch queue of its own,
/// timed on the clock that stops while the Mac sleeps, as dispatch timers are.
public final class DispatchWatchScheduler: WatchScheduler {
  private let queue = DispatchQueue(label: "keel.watch.scheduler")
  private let origin = SuspendingClock.now

  /// A scheduler with a serial queue of its own.
  public init() {}

  /// How long since this scheduler was made, on `SuspendingClock`.
  public func now() -> Duration { origin.duration(to: .now) }

  /// Runs `work` on this scheduler's queue `delay` from now, unless cancelled first.
  public func schedule(after delay: Duration, _ work: @escaping @Sendable () -> Void)
    -> any WatchTimer
  {
    let timer = DispatchWatchTimer()
    queue.asyncAfter(deadline: .now() + Self.interval(delay)) {
      if !timer.cancelled.load(ordering: .acquiring) { work() }
    }
    return timer
  }

  /// `delay` as whole nanoseconds for dispatch, never negative and capped where `Int` ends.
  static func interval(_ delay: Duration) -> DispatchTimeInterval {
    guard delay > .zero else { return .nanoseconds(0) }
    let (seconds, attoseconds) = delay.components
    guard seconds < Int64(Int.max / 1_000_000_000) else { return .never }
    return .nanoseconds(Int(seconds * 1_000_000_000 + attoseconds / 1_000_000_000))
  }
}

private final class DispatchWatchTimer: WatchTimer {
  let cancelled = Atomic(false)

  func cancel() { cancelled.store(true, ordering: .releasing) }
}
