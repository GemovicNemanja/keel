import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One row of a week strip: a tracker's name in its hue, its days and the app's count.
public struct KeelWeekRow: Sendable, Hashable {
  /// The row's name.
  public var name: String
  /// Its hue: the mark before the name and every day done.
  public var hue: DataHue
  /// Its days in the strip's order.
  public var days: [KeelCalendarCell]
  /// The app's count at the row's end: "6 of 7".
  public var count: String

  /// A row named `name` in `hue` with `days` and `count`.
  public init(name: String, hue: DataHue, days: [KeelCalendarCell], count: String) {
    self.name = name
    self.hue = hue
    self.days = days
    self.count = count
  }
}

/// Whether an open day draws its state under its ring: a day with nothing in it yet draws none.
func drawsUnderRing(_ state: KeelCalendarCell.State) -> Bool {
  switch state {
  case .notDone, .noEntry, .ahead: false
  default: true
  }
}

/// A week of several trackers, one row each, a square a day: done in the row's hue, part done in a
/// lighter step, skipped as a dash, not done, no entry outlined, not due a dot, and the open day a
/// dashed ring in the hue. The app's day labels head the columns, the marked one in ink, and its
/// count ends each row. VoiceOver reads the app's title and summary, and Audio Graphs each row.
public struct KeelWeekStrip: View {
  let title: String
  let dayLabels: [String]
  let markedDay: Int?
  let rows: [KeelWeekRow]
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A strip titled `title` with `dayLabels` over its columns, `markedDay` in ink, and `rows`.
  public init(
    title: String, dayLabels: [String], markedDay: Int? = nil, rows: [KeelWeekRow],
    words: KeelChartWords
  ) {
    self.title = title
    self.dayLabels = dayLabels
    self.markedDay = markedDay
    self.rows = rows
    self.words = words
  }

  var cell: CGFloat { tokens.space.s16 }

  /// The days' labels and a row a tracker, the names in one column as wide as the widest.
  public var body: some View {
    Grid(alignment: .leading, horizontalSpacing: tokens.space.s8, verticalSpacing: tokens.space.s8)
    {
      GridRow {
        Text(verbatim: title).keelType(.section, weight: .medium)
          .foregroundStyle(Color(tokens.color.muted))
        HStack(spacing: tokens.space.s4) {
          ForEach(Array(dayLabels.enumerated()), id: \.offset) { index, label in
            Text(verbatim: label)
              .keelType(.section, weight: index == markedDay ? .semibold : .regular)
              .foregroundStyle(Color(index == markedDay ? tokens.color.ink : tokens.color.muted))
              .frame(width: cell)
          }
        }
        Color.clear.frame(width: 0, height: 0).gridCellUnsizedAxes([.horizontal, .vertical])
      }
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        GridRow {
          HStack(spacing: tokens.space.s6) {
            RoundedRectangle(cornerRadius: tokens.space.s2).fill(tokens.hue(row.hue))
              .frame(width: tokens.space.s8, height: tokens.space.s8)
            Text(verbatim: row.name).keelType(.caption)
              .foregroundStyle(Color(tokens.color.body))
              .lineLimit(1)
          }
          .fixedSize()
          HStack(spacing: tokens.space.s4) {
            ForEach(Array(row.days.enumerated()), id: \.offset) { _, day in
              WeekCellView(cell: day, size: cell, hue: row.hue, round: false)
            }
          }
          Text(verbatim: row.count).keelType(.section).monospacedDigit()
            .foregroundStyle(Color(tokens.color.muted))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
      }
    }
    .keelAnimates(.state, value: rows)
    .chartAccessibility(descriptor)
  }

  var descriptor: SeriesDescriptor {
    let days = max(dayLabels.count, rows.map(\.days.count).max() ?? 0)
    let names = (0..<days).map { index in
      rows.lazy.compactMap { index < $0.days.count ? $0.days[index].spokenLabel : nil }.first
        ?? (index < dayLabels.count ? dayLabels[index] : "")
    }
    return SeriesDescriptor(
      words: words, categories: names,
      series: rows.map { row in .init(name: row.name, values: row.days.map(\.value)) },
      labels: names.indices.map { index in
        rows.lazy.compactMap { index < $0.days.count && $0.days[index].isOpen ? words.soFar : nil }
          .first
      },
      range: 0...4, gridlines: [])
  }
}

/// A week of one tracker as a row of circles, the app's label under each: done is the hue with a
/// check, still to come the inset fill, not due a dot, and the open day ringed in ink with its label
/// in ink. VoiceOver reads the app's title and summary, and Audio Graphs each day's state.
public struct KeelDayRow: View {
  let days: [KeelCalendarCell]
  let labels: [String]
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// `days` as circles in `hue` with `labels` under them.
  public init(days: [KeelCalendarCell], labels: [String], hue: DataHue, words: KeelChartWords) {
    self.days = days
    self.labels = labels
    self.hue = hue
    self.words = words
  }

  /// The circles and their labels, spread across the width.
  public var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(days.enumerated()), id: \.offset) { index, day in
        if index > 0 { Spacer(minLength: tokens.space.s4) }
        VStack(spacing: tokens.space.s6) {
          WeekCellView(cell: day, size: 2 * tokens.space.s16, hue: hue, round: true)
          Text(verbatim: index < labels.count ? labels[index] : "")
            .keelType(.section, weight: day.isOpen ? .medium : .regular)
            .foregroundStyle(Color(day.isOpen ? tokens.color.ink : tokens.color.muted))
            .fixedSize()
        }
      }
    }
    .keelAnimates(.state, value: days)
    .chartAccessibility(descriptor)
  }

  var descriptor: ChartDescriptor {
    let days = days.filter { $0.state != .outside }
    return ChartDescriptor(
      words: words,
      buckets: days.map {
        KeelChartBucket(label: $0.spokenLabel, value: $0.value, isOpen: $0.isOpen)
      },
      goal: nil, range: 0...4, continuous: false, pointLabels: days.map(\.stateWord))
  }
}

/// One day of a week strip, a square or a circle.
struct WeekCellView: View {
  let cell: KeelCalendarCell
  let size: CGFloat
  let hue: DataHue
  let round: Bool
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    // A circle is a square rounded by half its side.
    let shape = RoundedRectangle(
      cornerRadius: round ? size / 2 : tokens.radius.sm, style: round ? .circular : .continuous)
    ZStack {
      if !cell.isOpen || drawsUnderRing(cell.state) { fill(shape) }
      if cell.isOpen {
        if round {
          shape.strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
        } else {
          shape.strokeBorder(
            tokens.hue(hue),
            style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
        }
      }
    }
    .frame(width: size, height: size)
  }

  @ViewBuilder
  func fill(_ shape: RoundedRectangle) -> some View {
    switch cell.state {
    case .level(let step): shape.fill(tokens.ramp(hue, step))
    case .done:
      shape.fill(tokens.hue(hue))
        .overlay {
          if round {
            GlyphView(
              .check, size: tokens.line(.caption, weight: .medium),
              color: Color(tokens.color.surface))
          }
        }
    case .skipped:
      shape.fill(Color(tokens.data.empty))
        .overlay(
          Capsule().fill(Color(tokens.color.muted))
            .frame(width: size / 2, height: tokens.space.s2))
    case .paused: shape.fill(tokens.ramp(hue, RampStep.paused))
    case .notDone: shape.fill(Color(tokens.data.empty))
    case .noEntry:
      shape.fill(Color(tokens.data.missing))
        .overlay(
          shape.strokeBorder(Color(tokens.data.missingRing), lineWidth: ChartStroke.hairline))
    case .notDue:
      Circle().fill(Color(tokens.data.grid))
        .frame(
          width: round ? tokens.space.s4 : size / 5, height: round ? tokens.space.s4 : size / 5)
    case .ahead: shape.fill(Color(tokens.color.inset))
    case .outside: Color.clear
    }
  }
}
