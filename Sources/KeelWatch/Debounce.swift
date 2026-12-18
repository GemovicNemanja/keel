/// How long a burst of changes is gathered before it is reconciled. A burst is over once no change
/// has arrived for `quiet`, or once `longest` has passed since its first change, so a folder that
/// never stops changing is still reconciled.
public struct Debounce: Sendable, Hashable {
  /// How long no change must arrive before the burst counts as over.
  public var quiet: Duration
  /// The longest a burst is gathered from its first change.
  public var longest: Duration

  /// A debounce of `quiet` and `longest`.
  public init(quiet: Duration, longest: Duration) {
    self.quiet = quiet
    self.longest = longest
  }

  /// An editor's save is a few changes within tens of milliseconds: 300 ms of quiet gathers it
  /// whole, and a change is reconciled within 2 s however busy the folder.
  public static let standard = Self(quiet: .milliseconds(300), longest: .seconds(2))

  /// How much longer to wait at `now` for a burst whose first change arrived at `first` and whose
  /// latest at `last`; nil once it is due.
  func remaining(first: Duration, last: Duration, now: Duration) -> Duration? {
    let due = min(last + quiet, first + longest)
    return now < due ? due - now : nil
  }
}

/// What a reconcile reads again.
public enum WatchScope: Sendable, Hashable {
  /// Every watched path, whole.
  case everything
  /// Only below these paths, each at or below a watched path and spelled as the watcher was given
  /// it.
  case below(Set<String>)

  /// This scope widened by `other`: everything wins, and folders are gathered.
  func merged(with other: Self) -> Self {
    switch (self, other) {
    case (.below(let mine), .below(let theirs)): return .below(mine.union(theirs))
    default: return .everything
    }
  }
}

/// A reconcile that is due: what it reads, and whether the paths are watched again first.
struct Due: Hashable {
  var rearm: Bool
  var scope: WatchScope

  func merged(with other: Self) -> Self {
    Due(rearm: rearm || other.rearm, scope: scope.merged(with: other.scope))
  }
}

/// Changes waiting to be reconciled, timed on the scheduler's clock.
struct Pending {
  private var first: Duration?
  private var last = Duration.zero
  private var due: Due?

  /// Notes at `now` a reconcile as `due` asks for it, merged with what waits.
  mutating func mark(_ due: Due, at now: Duration) {
    if first == nil { first = now }
    last = now
    self.due = self.due.map { $0.merged(with: due) } ?? due
  }

  /// How much longer to wait at `now`; nil when nothing waits or the burst is due.
  func remaining(_ debounce: Debounce, now: Duration) -> Duration? {
    guard let first else { return nil }
    return debounce.remaining(first: first, last: last, now: now)
  }

  /// Takes what waits, nil when nothing does, and starts the next burst afresh.
  mutating func take() -> Due? {
    defer { self = Pending() }
    return due
  }
}
