import AppKit
import KeelDesignConfig
import KeelText
import SwiftUI

/// Lines kept as written, such as code or captured output: drawn whole while the widest fits its
/// box, and otherwise scrolling across inside it, the box keeping its width.
public struct KeelWideLines<Content: View>: View {
  let content: () -> Content

  /// The lines of `content`.
  public init(@ViewBuilder content: @escaping () -> Content) {
    self.content = content
  }

  /// The lines whole, or in a scroll view across.
  public var body: some View {
    ViewThatFits(in: .horizontal) {
      content()
      ScrollView(.horizontal) { content() }
        .scrollBounceBehavior(.basedOnSize)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// One line of code: its number and its text as written.
public struct KeelCodeLine: Sendable, Hashable {
  /// The line's number, shown before it.
  public var number: Int
  /// The line as written, made inert before it is drawn (`InertText.escape(_:keeping:)`).
  public var text: String

  /// Line `number`, reading `text`.
  public init(number: Int, text: String) {
    self.number = number
    self.text = text
  }
}

extension DesignTokens {
  /// The advance of one character of the face for quoted data, which is monospaced.
  func monoAdvance() -> CGFloat {
    let font = Faces.font(face(.mono, weight: .regular))
    return ("0" as NSString).size(withAttributes: [.font: font as NSFont]).width
  }
}

/// A line of code as written, wrapping where it is wider than its room: its leading spaces become
/// the indent every row of it keeps, so a wrapped indented line stays to the right of its own
/// start. A screen reader reads the line as written.
struct WrappedLine: View {
  let text: String
  let ink: DesignColor
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// The line's leading spaces and tabs, counted in columns, a tab as four, and the rest.
  static func indent(_ text: String) -> (columns: Int, rest: Substring) {
    var columns = 0
    var rest = Substring(text)
    while let first = rest.first, first == " " || first == "\t" {
      columns += first == "\t" ? 4 : 1
      rest = rest.dropFirst()
    }
    return (columns, rest)
  }

  var body: some View {
    let (columns, rest) = Self.indent(text)
    Text(verbatim: InertText.escape(String(rest), keeping: ["\t"]))
      .keelType(.mono, lineHeight: lineHeight)
      .foregroundStyle(Color(ink))
      .fixedSize(horizontal: false, vertical: true)
      .padding(.leading, CGFloat(columns) * tokens.monoAdvance())
      // A zero minimum makes the line as wide as its room, never wider: a line wrapped at a space
      // measures the space it ended its row on, a fraction past the edge.
      .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
      .accessibilityLabel(Text(verbatim: InertText.escape(text, keeping: ["\t"])))
  }
}

/// Code with its line numbers, in the face for quoted data on the inset fill: each line after its
/// number in the muted ink, the column of numbers as wide as the widest and at least `s12`, `s16`
/// before the code. A line wider than its room wraps under its own start, never under the
/// numbers, so each line has one number. A screen reader reads the lines, not the numbers.
public struct KeelCodeLines: View {
  let lines: [KeelCodeLine]
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// The code of `lines`, its lines `lineHeight` times their size apart (nil: the face's own).
  public init(_ lines: [KeelCodeLine], lineHeight: Double? = nil) {
    self.lines = lines
    self.lineHeight = lineHeight
  }

  /// The numbers' column for `lines`: wide enough for the most digits any number has.
  static func numbersWidth(_ lines: [KeelCodeLine], advance: CGFloat, least: CGFloat) -> CGFloat {
    let digits = String(lines.map(\.number).max() ?? 1).count
    return max(least, (CGFloat(digits) * advance).rounded(.up))
  }

  /// The numbered lines on the inset fill.
  public var body: some View {
    let roles = tokens.color
    let numbers = Self.numbersWidth(lines, advance: tokens.monoAdvance(), least: tokens.space.s12)
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
        HStack(alignment: .firstTextBaseline, spacing: tokens.space.s16) {
          Text(verbatim: String(line.number)).keelType(.mono, lineHeight: lineHeight)
            .foregroundStyle(Color(roles.muted))
            .frame(width: numbers, alignment: .trailing)
            .accessibilityHidden(true)
          WrappedLine(text: line.text, ink: roles.body, lineHeight: lineHeight)
        }
      }
    }
    .padding(.horizontal, tokens.space.s20)
    .padding(.vertical, tokens.space.s12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(roles.inset))
  }
}

/// What a diff's rows say beyond the lines: how a screen reader names a removed and an added
/// line, and what the row between two hunks shows and says. The words are the app's.
public struct KeelDiffWords: Sendable, Hashable {
  /// Said before a removed line, such as "Removed".
  public var removed: String
  /// Said before an added line, such as "Added".
  public var added: String
  /// What the row between two hunks shows, such as an ellipsis.
  public var gapMark: String
  /// What a screen reader says for that row, such as "Unchanged lines left out".
  public var gap: String

  /// Words naming removed and added lines, and the gap row's mark and its words.
  public init(removed: String, added: String, gapMark: String, gap: String) {
    self.removed = removed
    self.added = added
    self.gapMark = gapMark
    self.gap = gap
  }
}

/// A diff's hunks (`LineDiff.hunks(context:)`) on the inset fill: each line after its mark in the
/// face for quoted data, a removed line on the danger fill after a minus in the danger ink and an
/// added one on the success fill after a plus in the success ink, a kept line with no mark, and
/// the row between two hunks in the muted ink. A screen reader says each line as removed or
/// added in the app's words, and the gap row in words. A line wider than its room wraps under its
/// own start.
public struct KeelDiffLines: View {
  let rows: [LineDiff.Row]
  let before: [String]
  let after: [String]
  let words: KeelDiffWords
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// The rows of a diff of `before` against `after`, said with `words`, their lines `lineHeight`
  /// times their size apart (nil: the face's own).
  public init(
    _ rows: [LineDiff.Row], before: [String], after: [String], words: KeelDiffWords,
    lineHeight: Double? = nil
  ) {
    self.rows = rows
    self.before = before
    self.after = after
    self.words = words
    self.lineHeight = lineHeight
  }

  /// One row as drawn and said.
  struct Shown: Equatable {
    var mark: String
    var text: String
    var change: LineDiff.Change?
    var announcement: String
  }

  /// What `row` draws and what a screen reader says for it; a line whose index is past its
  /// version reads as empty.
  static func shown(
    _ row: LineDiff.Row, before: [String], after: [String], words: KeelDiffWords
  ) -> Shown {
    switch row {
    case .gap:
      return Shown(mark: "", text: words.gapMark, change: nil, announcement: words.gap)
    case .line(let line):
      let version = line.change == .removed ? before : after
      let text = version.indices.contains(line.index) ? version[line.index] : ""
      switch line.change {
      case .removed:
        return Shown(
          mark: "-", text: text, change: .removed, announcement: "\(words.removed), \(text)")
      case .added:
        return Shown(mark: "+", text: text, change: .added, announcement: "\(words.added), \(text)")
      case .same:
        return Shown(mark: "", text: text, change: .same, announcement: text)
      }
    }
  }

  /// The rows on the inset fill.
  public var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        line(Self.shown(row, before: before, after: after, words: words))
      }
    }
    .padding(.vertical, tokens.space.s8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(tokens.color.inset))
  }

  func line(_ shown: Shown) -> some View {
    let roles = tokens.color
    let (mark, fill): (DesignColor, DesignColor?) =
      switch shown.change {
      case .removed: (roles.danger, roles.dangerBg)
      case .added: (roles.ok, roles.okBg)
      case .same, nil: (roles.muted, nil)
      }
    return HStack(alignment: .firstTextBaseline, spacing: tokens.space.s12) {
      Text(verbatim: shown.mark).keelType(.mono, lineHeight: lineHeight)
        .foregroundStyle(Color(mark))
        .frame(width: tokens.space.s8, alignment: .leading)
      WrappedLine(
        text: shown.text, ink: shown.change == nil ? roles.muted : roles.body,
        lineHeight: lineHeight)
    }
    .padding(.horizontal, tokens.space.s20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(fill.map { Color($0) } ?? .clear)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: shown.announcement))
  }
}

/// One entry of captured output: a line from one of the two streams, numbered or not, or the
/// words saying what a capture left out.
public enum KeelOutputEntry: Sendable, Hashable {
  /// A line as written, its number when the output is numbered, and whether it came on the error
  /// stream.
  case line(number: Int?, text: String, isError: Bool)
  /// What the capture left out, in the app's words, such as how many bytes it lost.
  case gap(String)
}

/// Captured output, both streams in the order the app gives them, in the face for quoted data on
/// the inset fill: each line kept whole, the box scrolling across when the widest is wider than
/// it; a standard output line in the body ink, an error line in the danger ink on the danger fill
/// across the box, and what the capture left out in the muted ink. Every character that would
/// draw as nothing is shown as its escape (`InertText`). Lines arrive as they are written, never
/// animated. A screen reader says an error line after the app's `errorLabel`.
public struct KeelOutputLines: View {
  let entries: [KeelOutputEntry]
  let errorLabel: String
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// The output of `entries`, an error line said after `errorLabel`, its lines `lineHeight`
  /// times their size apart (nil: the face's own).
  public init(_ entries: [KeelOutputEntry], errorLabel: String, lineHeight: Double? = nil) {
    self.entries = entries
    self.errorLabel = errorLabel
    self.lineHeight = lineHeight
  }

  /// The entry's text as drawn: its number before it, a space apart, and every invisible
  /// character escaped; an empty line is one space, so it keeps its height.
  static func drawn(_ entry: KeelOutputEntry) -> String {
    switch entry {
    case .line(let number, let text, _):
      let line = InertText.escape(text, keeping: ["\t"])
      let numbered = number.map { "\($0) \(line)" } ?? line
      return numbered.isEmpty ? " " : numbered
    case .gap(let text):
      return text
    }
  }

  /// What a screen reader says for the entry: an error line after `errorLabel`.
  static func announcement(_ entry: KeelOutputEntry, errorLabel: String) -> String {
    switch entry {
    case .line(_, let text, let isError):
      let line = InertText.escape(text, keeping: ["\t"])
      return isError ? "\(errorLabel): \(line)" : line
    case .gap(let text):
      return text
    }
  }

  /// The lines on the inset fill.
  public var body: some View {
    KeelWideLines {
      VStack(alignment: .leading, spacing: 0) {
        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
          row(entry)
        }
      }
    }
    .padding(.vertical, tokens.space.s8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(tokens.color.inset))
    .transaction { $0.animation = nil }
  }

  func row(_ entry: KeelOutputEntry) -> some View {
    let roles = tokens.color
    let isError: Bool
    let ink: DesignColor
    switch entry {
    case .line(_, _, let error):
      isError = error
      ink = error ? roles.danger : roles.body
    case .gap:
      isError = false
      ink = roles.muted
    }
    return Text(verbatim: Self.drawn(entry)).keelType(.mono, lineHeight: lineHeight)
      .foregroundStyle(Color(ink))
      .lineLimit(1)
      .fixedSize()
      .textSelection(.enabled)
      .padding(.horizontal, tokens.space.s20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(isError ? Color(roles.dangerBg) : .clear)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: Self.announcement(entry, errorLabel: errorLabel)))
  }
}
