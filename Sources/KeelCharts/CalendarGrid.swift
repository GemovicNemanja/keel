import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One day of a calendar grid.
public struct KeelCalendarCell: Sendable, Hashable {
  /// What the day holds. Each state has its own shape, so none is told by colour alone.
  public enum State: Sendable, Hashable {
    /// A value on the hue's heat ramp: 0 is the lightest step, 4 the full hue.
    case level(Int)
    /// Done: a square in the full hue.
    case done
    /// Skipped on purpose: a ring in the hue, empty inside.
    case skipped
    /// Paused: a square in the hue's pale step.
    case paused
    /// Due and not done: a square in the empty fill.
    case notDone
    /// Nothing was entered: an empty square with a dashed outline.
    case noEntry
    /// Not due that day: a small dot.
    case notDue
    /// A day still to come: the inset fill.
    case ahead
    /// Outside the span the grid covers: nothing is drawn.
    case outside
  }

  /// What the day holds.
  public var state: State
  /// Whether the day is still open, such as today: ringed in ink.
  public var isOpen: Bool
  /// The day's name for VoiceOver: "Monday 3 February".
  public var spokenLabel: String
  /// The app's words for the day's state for VoiceOver: "Skipped".
  public var stateWord: String

  /// A day in `state`, read by VoiceOver as `spokenLabel` and `stateWord`.
  public init(state: State, isOpen: Bool = false, spokenLabel: String, stateWord: String) {
    self.state = state
    self.isOpen = isOpen
    self.spokenLabel = spokenLabel
    self.stateWord = stateWord
  }

  /// The day's value for Audio Graphs: its ramp step, 1 for done, 0 for due and not done, and none
  /// for every day that holds no value.
  var value: Double? {
    switch state {
    case .level(let step): Double(step)
    case .done: 1
    case .notDone: 0
    case .skipped, .paused, .noEntry, .notDue, .ahead, .outside: nil
    }
  }
}

/// A label above a calendar grid's column, such as a month's name over its first week.
public struct KeelCalendarColumnLabel: Sendable, Hashable {
  /// The column it starts over, counted from 0.
  public var column: Int
  /// Its words.
  public var text: String

  /// A label over `column`.
  public init(column: Int, text: String) {
    self.column = column
    self.text = text
  }
}

/// Days as squares in columns, one column a week, the app's first weekday at the top: a habit's
/// year, a few weeks of a value on a heat ramp, a year in squares. Done, skipped, paused, not done,
/// no entry, not due and an open day each have their own shape; a value on the ramp darkens with
/// it. The app gives the cell size and the gap, its row and column labels, and the words VoiceOver
/// reads: its title and summary, and each day's name and state for Audio Graphs.
public struct KeelCalendarGrid: View {
  let columns: [[KeelCalendarCell]]
  let rowLabels: [String]
  let columnLabels: [KeelCalendarColumnLabel]
  let cell: CGFloat
  let gap: CGFloat
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A grid of `columns`, each a week's cells from the top, `cell` points square and `gap` apart,
  /// in `hue`, with `rowLabels` beside the rows and `columnLabels` above the columns.
  public init(
    columns: [[KeelCalendarCell]], rowLabels: [String] = [],
    columnLabels: [KeelCalendarColumnLabel] = [], cell: CGFloat, gap: CGFloat, hue: DataHue,
    words: KeelChartWords
  ) {
    self.columns = columns
    self.rowLabels = rowLabels
    self.columnLabels = columnLabels
    self.cell = cell
    self.gap = gap
    self.hue = hue
    self.words = words
  }

  var rows: Int { columns.map(\.count).max() ?? 0 }

  /// The labels and the days.
  public var body: some View {
    HStack(alignment: .top, spacing: tokens.space.s6) {
      if !rowLabels.isEmpty {
        VStack(alignment: .leading, spacing: 0) {
          if !columnLabels.isEmpty { labelRow(Text(verbatim: " ")) }
          VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(rowLabels.enumerated()), id: \.offset) { _, label in
              label.isEmpty
                ? AnyView(Color.clear.frame(height: cell))
                : AnyView(
                  Text(verbatim: label).keelType(.section)
                    .foregroundStyle(Color(tokens.color.muted))
                    .frame(height: cell))
            }
          }
        }
        .fixedSize()
      }
      VStack(alignment: .leading, spacing: 0) {
        if !columnLabels.isEmpty {
          labelRow(
            ZStack(alignment: .topLeading) {
              ForEach(columnLabels, id: \.self) { label in
                Text(verbatim: label.text).keelType(.section)
                  .foregroundStyle(Color(tokens.color.muted))
                  .fixedSize()
                  .offset(x: CGFloat(label.column) * (cell + gap))
              }
            })
        }
        HStack(alignment: .top, spacing: gap) {
          ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
            VStack(spacing: gap) {
              ForEach(Array(column.enumerated()), id: \.offset) { _, day in
                CalendarCellView(cell: day, size: cell, hue: hue)
              }
            }
          }
        }
      }
    }
    .keelAnimates(.state, value: columns)
    .chartAccessibility(descriptor)
  }

  func labelRow(_ content: some View) -> some View {
    content
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .frame(height: (tokens.type.size.section * tokens.type.lineHeight.standard).rounded(.up))
      .padding(.bottom, tokens.space.s4)
  }

  var descriptor: ChartDescriptor {
    let days = columns.flatMap { $0 }.filter { $0.state != .outside }
    let buckets = days.map {
      KeelChartBucket(label: $0.spokenLabel, value: $0.value, isOpen: $0.isOpen)
    }
    return ChartDescriptor(
      words: words, buckets: buckets, goal: nil, range: 0...4, continuous: false,
      pointLabels: days.map(\.stateWord))
  }
}

/// One day's square.
struct CalendarCellView: View {
  let cell: KeelCalendarCell
  let size: CGFloat
  let hue: DataHue
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let radius = tokens.space.s2
    let shape = RoundedRectangle(cornerRadius: radius)
    ZStack {
      switch cell.state {
      case .level(let step): shape.fill(tokens.ramp(hue, step))
      case .done: shape.fill(tokens.hue(hue))
      case .skipped: shape.strokeBorder(tokens.hue(hue), lineWidth: ChartStroke.mark)
      case .paused: shape.fill(tokens.ramp(hue, RampStep.paused))
      case .notDone: shape.fill(Color(tokens.data.empty))
      case .noEntry:
        shape.fill(Color(tokens.data.missing))
          .overlay(
            shape.strokeBorder(Color(tokens.data.missingRing), lineWidth: ChartStroke.hairline))
      case .notDue:
        Circle().fill(Color(tokens.data.grid)).frame(width: size / 3, height: size / 3)
      case .ahead: shape.fill(Color(tokens.color.inset))
      case .outside: Color.clear
      }
      if cell.isOpen {
        shape.strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
      }
    }
    .frame(width: size, height: size)
  }
}
