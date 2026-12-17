/// A line diff of two versions of a text: every line of both in order, each kept, removed or
/// added, and the hunks a reader is shown of it. The lines the versions share at the start and
/// end are kept as they are; the lines between are compared with `Array.difference(from:)`, unless
/// there are more of them than the limit, when each is shown removed and then added.
public struct LineDiff: Sendable, Equatable {
  /// Whether a line is in both versions, only the earlier one or only the later one.
  public enum Change: Sendable, Equatable {
    /// In both versions.
    case same
    /// Only in the earlier version.
    case removed
    /// Only in the later version.
    case added
  }

  /// One line of the diff: what happened to it, and its index in the version it comes from, the
  /// earlier one for a removed line and the later one otherwise.
  public struct Line: Sendable, Equatable {
    /// What happened to the line.
    public let change: Change
    /// The line's index in the earlier version when removed, in the later one otherwise.
    public let index: Int
  }

  /// One row of the hunks: a line of the diff, or a gap where kept lines are left out between two
  /// hunks.
  public enum Row: Sendable, Equatable {
    /// A line of the diff.
    case line(Line)
    /// Kept lines left out between two hunks, from this index in the later version.
    case gap(from: Int)
  }

  /// The default limit: at most 2,000 lines between the shared start and end are compared line
  /// by line, so the slowest comparison, of versions with no line in common, stays within tens of
  /// milliseconds in a release build.
  public static let defaultLimit = 2_000

  /// Every line of both versions, in order. On a tie a removal comes before the addition that
  /// replaces it.
  public let lines: [Line]

  /// The diff of `before` against `after`. When the lines between those they share at the start
  /// and the end number more than `limit` together, each is shown removed and then added.
  public init<Element: Equatable>(
    before: [Element], after: [Element], limit: Int = LineDiff.defaultLimit
  ) {
    let prefix = zip(before, after).prefix(while: { $0 == $1 }).count
    let suffix = zip(before[prefix...].reversed(), after[prefix...].reversed())
      .prefix(while: { $0 == $1 }).count
    let old = Array(before[prefix..<(before.count - suffix)])
    let new = Array(after[prefix..<(after.count - suffix)])
    var lines = (0..<prefix).map { Line(change: .same, index: $0) }
    if old.count + new.count > limit {
      lines += old.indices.map { Line(change: .removed, index: prefix + $0) }
      lines += new.indices.map { Line(change: .added, index: prefix + $0) }
    } else {
      var (removed, inserted) = (Set<Int>(), Set<Int>())
      for change in new.difference(from: old) {
        switch change {
        case .remove(let offset, _, _): removed.insert(offset)
        case .insert(let offset, _, _): inserted.insert(offset)
        }
      }
      var (i, j) = (0, 0)
      while i < old.count || j < new.count {
        if i < old.count && removed.contains(i) {
          lines.append(Line(change: .removed, index: prefix + i))
          i += 1
        } else if j < new.count && inserted.contains(j) {
          lines.append(Line(change: .added, index: prefix + j))
          j += 1
        } else {
          lines.append(Line(change: .same, index: prefix + j))
          i += 1
          j += 1
        }
      }
    }
    let shift = after.count - suffix
    lines += (0..<suffix).map { Line(change: .same, index: shift + $0) }
    self.lines = lines
  }

  /// The hunks: each run of changed lines with up to `context` kept lines before and after it,
  /// and a gap row between two hunks. A gap that would leave out a single kept line shows that
  /// line instead. Kept lines before the first hunk and after the last are left out with no gap
  /// row. A diff with no change has no hunk.
  public func hunks(context: Int) -> [Row] {
    let changed = lines.indices.filter { lines[$0].change != .same }
    guard let first = changed.first, let last = changed.last else { return [] }
    // Clamped so a context as large as `Int.max` cannot overflow, and each slot is marked once,
    // so a wide context over many changes stays linear.
    let context = min(max(0, context), lines.count)
    var shown = [Bool](repeating: false, count: lines.count)
    var marked = 0
    for position in changed {
      let end = min(lines.count, position + context + 1)
      for slot in max(marked, position - context)..<max(marked, end) { shown[slot] = true }
      marked = max(marked, end)
    }
    var position = first
    while position < last {
      guard !shown[position] else {
        position += 1
        continue
      }
      let end = shown[position...].firstIndex(of: true) ?? lines.count
      if end - position == 1 { shown[position] = true }
      position = end
    }
    var rows: [Row] = []
    var inGap = false
    for position in max(0, first - context)...min(lines.count - 1, last + context) {
      if shown[position] {
        rows.append(.line(lines[position]))
        inGap = false
      } else if !inGap {
        rows.append(.gap(from: lines[position].index))
        inGap = true
      }
    }
    return rows
  }
}
