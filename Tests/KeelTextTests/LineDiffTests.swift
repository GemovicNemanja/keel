import KeelText
import Testing

@Suite struct LineDiffTests {
  // The diff written as text: a space for a kept line, - for a removed one, + for an added one.
  static func render(_ before: [String], _ after: [String], limit: Int = LineDiff.defaultLimit)
    -> [String]
  {
    LineDiff(before: before, after: after, limit: limit).lines.map { line in
      switch line.change {
      case .same: " " + after[line.index]
      case .removed: "-" + before[line.index]
      case .added: "+" + after[line.index]
      }
    }
  }

  static func hunks(_ before: [String], _ after: [String], context: Int) -> [String] {
    LineDiff(before: before, after: after).hunks(context: context).map { row in
      switch row {
      case .gap: "~"
      case .line(let line):
        switch line.change {
        case .same: " " + after[line.index]
        case .removed: "-" + before[line.index]
        case .added: "+" + after[line.index]
        }
      }
    }
  }

  @Test func removesThenAddsAChangedLineAndKeepsTheRest() {
    let before = ["set -eu", "curl v1", "  -H auth", "mv a b"]
    let after = ["set -eu", "curl v2", "  -H auth", "  --retry 2", "mv a b"]
    #expect(
      Self.render(before, after) == [
        " set -eu", "-curl v1", "+curl v2", "   -H auth", "+  --retry 2", " mv a b",
      ])
  }

  @Test func keepsIdenticalVersionsAndSendsEmptySidesOneWay() {
    let same = ["a", "b"]
    #expect(LineDiff(before: same, after: same).lines.allSatisfy { $0.change == .same })
    #expect(Self.render([], ["a", "b"]) == ["+a", "+b"])
    #expect(Self.render(["a", "b"], []) == ["-a", "-b"])
    #expect(LineDiff(before: [String](), after: []).lines.isEmpty)
  }

  @Test func showsEveryLineOfBothVersionsOnceInOrder() {
    let before = ["a", "x", "b", "y", "c"]
    let after = ["a", "b", "z", "c", "w"]
    let diff = LineDiff(before: before, after: after)
    let keptOrAdded = diff.lines.filter { $0.change != .removed }.map(\.index)
    let keptOrRemoved = diff.lines.filter { $0.change != .added }
    #expect(keptOrAdded == Array(after.indices))
    #expect(keptOrRemoved.count == before.count)
    let removed = diff.lines.filter { $0.change == .removed }.map(\.index)
    #expect(removed == [1, 3])
  }

  @Test func comparesAnyEquatableLines() {
    let text = "a\nb\nc"
    let diff = LineDiff(before: text.split(separator: "\n"), after: "a\nc".split(separator: "\n"))
    #expect(diff.lines.map(\.change) == [.same, .removed, .same])
    #expect(diff.lines.map(\.index) == [0, 1, 1])
  }

  // Past the limit, every line between the shared start and end is shown removed, then added.
  @Test func staysWithinItsLimit() {
    let before = ["kept"] + (0..<1_001).map { "a\($0)" } + ["end"]
    let after = ["kept"] + (0..<1_000).map { "b\($0)" } + ["end"]
    let diff = LineDiff(before: before, after: after)
    #expect(diff.lines.count == 2 + 1_001 + 1_000)
    #expect(diff.lines.first == LineDiff(before: ["kept"], after: ["kept"]).lines.first)
    #expect(diff.lines[1...1_001].allSatisfy { $0.change == .removed })
    #expect(diff.lines[1_002...2_001].allSatisfy { $0.change == .added })
    #expect(diff.lines.last?.change == .same)
    #expect(diff.lines.last?.index == after.count - 1)
    let small = Self.render(["a", "x", "b"], ["a", "b", "y"], limit: 2)
    #expect(small == [" a", "-x", "-b", "+b", "+y"])
    let within = Self.render(["a", "x", "b"], ["a", "b", "y"], limit: 4)
    #expect(within == [" a", "-x", " b", "+y"])
  }

  @Test func showsOneKeptLineAroundAChangeAndNoneBeyond() {
    let before = ["---", "name: a", "tags: [x]", "params:", "---", "", "## Run"]
    let after = [
      "---", "name: a", "tags: [x]", "schedule:", "  - every: week", "params:", "---", "", "## Run",
    ]
    #expect(
      Self.hunks(before, after, context: 1) == [
        " tags: [x]", "+schedule:", "+  - every: week", " params:",
      ])
  }

  @Test func partsHunksFarApartAndJoinsNearOnes() {
    let before = ["a", "b", "c", "d", "e", "f", "g", "h"]
    let far = ["A", "b", "c", "d", "e", "f", "g", "H"]
    #expect(Self.hunks(before, far, context: 1) == ["-a", "+A", " b", "~", " g", "-h", "+H"])
    // Three kept lines between two changes: a gap would hide only the middle one, so it shows.
    let near = ["A", "b", "c", "d", "E", "f", "g", "h"]
    #expect(
      Self.hunks(before, near, context: 1) == ["-a", "+A", " b", " c", " d", "-e", "+E", " f"])
    let rows = LineDiff(before: before, after: far).hunks(context: 1)
    #expect(rows.contains(.gap(from: 2)))
    #expect(Self.hunks(before, far, context: 0) == ["-a", "+A", "~", "-h", "+H"])
  }

  @Test func putsEveryChangeInAHunk() {
    let same = ["a", "b"]
    #expect(LineDiff(before: same, after: same).hunks(context: 1).isEmpty)
    let before = ["a", "x", "b", "c", "d", "e", "y", "c", "w"]
    let after = ["a", "b", "z", "c", "d", "e", "f", "c", "q", "w"]
    let diff = LineDiff(before: before, after: after)
    let changedInRows = diff.hunks(context: 1).filter { row in
      if case .line(let line) = row { line.change != .same } else { false }
    }
    #expect(changedInRows.count == diff.lines.filter { $0.change != .same }.count)
    #expect(diff.hunks(context: -1) == diff.hunks(context: 0))
  }

  // A context wider than the diff shows every line from the first to the last, and the widest
  // one a caller can pass does not overflow.
  @Test func takesAnyContext() {
    let before = ["a", "b", "c", "d", "e", "f", "g", "h"]
    let after = ["a", "B", "c", "d", "e", "f", "G", "h"]
    let diff = LineDiff(before: before, after: after)
    let all = diff.lines.map(LineDiff.Row.line)
    #expect(diff.hunks(context: diff.lines.count) == all)
    #expect(diff.hunks(context: .max) == all)
  }
}
