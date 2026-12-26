import KeelDesign
import KeelDesignConfig
import SwiftUI

@testable import KeelCharts

// The sheets `make snapshots` draws for review beside the canvas: every chart in every state, each
// in a panel as an app lays one, with its legend and its summary sentence under it.

/// A labelled sheet on the canvas colour, 400 points wide like the canvas's chart columns.
struct ChartSheet<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s16) {
      Text(verbatim: title).keelType(.heading, weight: .semibold)
        .foregroundStyle(Color(tokens.color.ink))
      content()
    }
    .padding(tokens.space.s24)
    .frame(width: 400, alignment: .topLeading)
    .background(Color(tokens.color.canvas))
  }
}

/// A chart in a panel with its section label above and its summary sentence below, as the canvas
/// lays one out.
struct Panel<Content: View>: View {
  let label: String
  let summary: String
  @ViewBuilder let content: () -> Content
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s8) {
      Text(verbatim: label).keelType(.section, weight: .medium)
        .foregroundStyle(Color(tokens.color.muted))
      VStack(alignment: .leading, spacing: tokens.space.s12) { content() }
        .padding(tokens.space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          RoundedRectangle(cornerRadius: tokens.radius.lg).fill(Color(tokens.color.surface))
        )
        .overlay(
          RoundedRectangle(cornerRadius: tokens.radius.lg)
            .strokeBorder(Color(tokens.color.edge), lineWidth: 1))
      Text(verbatim: summary).keelType(.body, lineHeight: tokens.type.lineHeight.relaxed)
        .foregroundStyle(Color(tokens.color.body))
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct ProgressSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Goal track and ring") {
      Panel(label: "At least, under way, ahead of pace", summary: "1,250 of 2,500 so far.") {
        KeelGoalBar(
          value: 1_250, goal: 2_500, pace: 1_000, hue: .sky, title: "Today",
          summary: "1,250 of 2,500 so far.")
      }
      Panel(label: "At least, met; and nothing yet", summary: "2,600 of 2,500. None yet.") {
        KeelGoalBar(value: 2_600, goal: 2_500, hue: .sky, title: "Today", summary: "")
        KeelGoalBar(value: 0, goal: 2_500, pace: 900, hue: .sky, title: "Today", summary: "")
      }
      Panel(label: "At most: used so far, then over", summary: "158 of 400 so far; then over.") {
        KeelGoalBar(
          value: 158, goal: 400, kind: .atMost, hue: .orange, title: "Today", summary: "")
        KeelGoalBar(
          value: 2_450, goal: 2_300, kind: .atMost, hue: .orange, title: "Today", summary: "")
      }
      Panel(label: "Rings: ahead of pace, behind it, over a limit", summary: "23 of 40.") {
        HStack(spacing: tokens.space.s16) {
          KeelGoalRing(
            value: 23, goal: 40, pace: 21, hue: .violet, diameter: 76, valueText: "23",
            caption: "of 40", title: "This year", summary: "23 of 40, 2 ahead.")
          KeelGoalRing(
            value: 12, goal: 40, pace: 21, hue: .teal, diameter: 76, valueText: "12",
            caption: "of 40", title: "This year", summary: "12 of 40, 9 behind.")
          KeelGoalRing(
            value: 5, goal: 4, kind: .atMost, hue: .orange, diameter: 76, valueText: "5",
            caption: "of 4", title: "This week", summary: "5 of 4.")
        }
      }
    }
  }
}

struct BarSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Bars") {
      Panel(
        label: "A week in a tile: a gap, a zero, today so far",
        summary: "1,250 of 2,000 so far today. Goal met on 2 of the last 6 days."
      ) {
        KeelBarChart(buckets: week, goal: .atLeast(2_000), hue: .sky, words: words())
          .frame(width: 112, height: 48)
      }
      Panel(
        label: "Thirty days: three gaps, today so far",
        summary: "Averaged 2,070 over the 26 logged days; 3 days have no entry."
      ) {
        KeelBarChart(buckets: month, goal: .atLeast(2_000), hue: .sky, words: words())
          .frame(height: 96)
        KeelChartLegend([
          .init(.full(.sky), "Goal met"), .init(.light(.sky), "Under goal"),
          .init(.gap, "No entry"), .init(.goal, "Goal 2,000"),
        ])
      }
      Panel(
        label: "At most, with the limit's words; no goal judged",
        summary: "289 a day over the 5 full days; above 400 once."
      ) {
        KeelBarChart(
          buckets: [
            .init(label: "Thu", value: 310), .init(label: "Fri", value: 260),
            .init(label: "Sat", value: 430), .init(label: "Sun", value: 190),
            .init(label: "Mon", value: nil), .init(label: "Tue", value: 255),
            .init(label: "Today", value: 158, isOpen: true, isMarked: true),
          ], goal: .atMost(400), goalLabel: "400 mg", hue: .orange, words: words()
        )
        .frame(height: 96)
      }
      Panel(label: "A band behind the bars", summary: "Within the band on 5 of 7 days.") {
        KeelBarChart(
          buckets: week.map { KeelChartBucket(label: $0.label, value: $0.value) },
          goal: .band(1_800...2_200), hue: .teal, words: words()
        )
        .frame(height: 72)
      }
    }
  }
}

struct LineSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let levels = [
      KeelChartTick(value: 84, label: "84"), KeelChartTick(value: 82, label: "82"),
      KeelChartTick(value: 80, label: "80"), KeelChartTick(value: 78, label: "78"),
    ]
    let scale: [Double?] = [
      4, 4, 3, 5, 5, nil, 3, 2, 2, nil, 4, 3, 3, 4, 2, 4, 4, 3, nil, 5, 4, 3, 4,
    ]
    let scored = scale.enumerated().map { index, value in
      KeelChartBucket(
        label: index == 0 ? "17 Nov" : index == 11 ? "1 Dec" : index == 22 ? "Today" : "",
        value: value, isMarked: index == 22, spokenLabel: "Day \(index + 1)")
    }
    ChartSheet(title: "Lines") {
      Panel(
        label: "Values behind a trend, carried dotted across a gap",
        summary: "The trend went from 82.5 to 80.2 over 90 days, from 61 readings."
      ) {
        KeelLineChart(
          points: readings, trend: trend, goal: .atLeast(78), ticks: levels, domain: 77.5...84.5,
          gaps: .dotted, hue: .slate, words: words()
        )
        .frame(height: 120)
        KeelChartLegend([
          .init(.dot(.slate), "Each reading"), .init(.line(.slate), "10-day trend"),
          .init(.dotted(.slate), "No readings"), .init(.goal, "Goal 78"),
        ])
      }
      Panel(
        label: "Joined values, each gap marked",
        summary: "3.6 on average over 20 of 23 days; the line breaks on the 3 days with no entry."
      ) {
        KeelLineChart(
          points: scored,
          ticks: [
            KeelChartTick(value: 5, label: "High"), KeelChartTick(value: 3, label: "Middle"),
            KeelChartTick(value: 1, label: "Low"),
          ], domain: 0.6...5.4, gaps: .marked, hue: .lime, words: words()
        )
        .frame(height: 72)
      }
      Panel(label: "Broken at gaps, in a band", summary: "Within the band on 14 of 20 days.") {
        KeelLineChart(
          points: scored.map { KeelChartBucket(label: $0.label, value: $0.value) },
          goal: .band(3...4), domain: 0.6...5.4, hue: .teal, words: words()
        )
        .frame(height: 64)
      }
      Panel(label: "Spark lines in tiles", summary: "A gap in the first.") {
        HStack(spacing: tokens.space.s16) {
          KeelLineChart(
            points: [1.2, 1.0, 1.1, nil, nil, 1.3, 1.4, 1.35, 1.6, 1.7].map {
              KeelChartBucket(label: "", value: $0)
            }, style: .spark, hue: .sky, words: words()
          )
          .frame(width: 56, height: 22)
          KeelLineChart(
            points: [3, 4, 3.5, 4.2, 4.8, 4.4, 5].map { KeelChartBucket(label: "", value: $0) },
            style: .spark, hue: .violet, words: words()
          )
          .frame(width: 56, height: 22)
        }
      }
    }
  }
}

struct CalendarSheet: View {
  @Environment(\.keelTokens) private var tokens

  /// Twenty-six weeks of a weekday routine: done, a few skipped, a paused fortnight, a few missed,
  /// weekends not due, weeks before the start outside, today open.
  var routine: [[KeelCalendarCell]] {
    (0..<26).map { week in
      (0..<7).map { day in
        let state: KeelCalendarCell.State
        if week < 4 {
          state = .outside
        } else if day >= 5 {
          state = .notDue
        } else if (14..<16).contains(week) {
          state = .paused
        } else if (week * 7 + day) % 17 == 3 {
          state = .skipped
        } else if (week * 7 + day) % 13 == 5 {
          state = .notDone
        } else if week == 25 && day > 2 {
          state = .outside
        } else {
          state = .done
        }
        return KeelCalendarCell(
          state: state, isOpen: week == 25 && day == 2, spokenLabel: "Week \(week) day \(day)",
          stateWord: "\(state)")
      }
    }
  }

  var ramp: [[KeelCalendarCell]] {
    (0..<12).map { week in
      (0..<7).map { day in
        let n = (week * 7 + day) * 29 % 11
        let state: KeelCalendarCell.State = n < 5 ? .notDone : .level(n - 6)
        return KeelCalendarCell(
          state: state, isOpen: week == 11 && day == 2, spokenLabel: "Week \(week) day \(day)",
          stateWord: "")
      }
    }
  }

  var squares: [[KeelCalendarCell]] {
    (0..<26).map { column in
      (0..<12).map { row in
        let n = (column * 12 + row) * 37 % 23
        let state: KeelCalendarCell.State =
          column == 25 && row > 6 ? .outside : n == 4 || n == 9 ? .noEntry : .level(n % 5)
        return KeelCalendarCell(
          state: state, isOpen: column == 25 && row == 6, spokenLabel: "\(column) \(row)",
          stateWord: "")
      }
    }
  }

  var body: some View {
    ChartSheet(title: "Calendar grids") {
      Panel(
        label: "Half a year of a routine: every state",
        summary: "Done on 187 of 203 due days. Each column is a week, Monday at the top."
      ) {
        KeelCalendarGrid(
          columns: routine,
          columnLabels: [
            .init(column: 0, text: "Jul"), .init(column: 4, text: "Aug"),
            .init(column: 9, text: "Sep"), .init(column: 13, text: "Oct"),
            .init(column: 17, text: "Nov"), .init(column: 22, text: "Dec"),
          ], cell: 9, gap: 3, hue: .amber, words: words())
        KeelChartLegend([
          .init(.full(.amber), "Done"), .init(.ring(.amber), "Skipped"),
          .init(.paused(.amber), "Paused"), .init(.empty, "Not done"),
          .init(.notDue, "Not due"), .init(.open, "Today"),
        ])
      }
      Panel(label: "Twelve weeks on a heat ramp", summary: "On 37 of the last 80 days.") {
        KeelCalendarGrid(
          columns: ramp, rowLabels: ["M", "T", "W", "T", "F", "S", "S"], cell: 20, gap: 6,
          hue: .orange, words: words())
        KeelChartLegend([.init(.ramp(.orange), "Stronger colour, more"), .init(.empty, "None")])
      }
      Panel(label: "A year in squares, days with no entry outlined", summary: "308 of 350 days.") {
        KeelCalendarGrid(columns: squares, cell: 9, gap: 3, hue: .lime, words: words())
        KeelChartLegend([
          .init(.step(.lime, 0), "1"), .init(.step(.lime, 2), "3"), .init(.step(.lime, 4), "5"),
          .init(.noEntry, "None"),
        ])
      }
    }
  }
}

struct TileSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Metric tiles") {
      HStack(alignment: .top, spacing: tokens.space.s12) {
        KeelMetricTile(
          label: "Intake", glyph: .droplet, hue: .sky, value: "1,850", unit: "mL",
          state: KeelMetricState(words: "On track", glyph: .check, tone: .ok),
          delta: KeelMetricDelta(direction: .up, words: "+12%", period: "vs last week")
        ) {
          KeelLineChart(
            points: [1.2, 1.0, 1.1, nil, nil, 1.3, 1.4, 1.35, 1.6, 1.7].map {
              KeelChartBucket(label: "", value: $0)
            }, style: .spark, hue: .sky, words: words()
          )
          .frame(width: 56, height: 22)
        }
        KeelMetricTile(
          label: "Reading", glyph: .checkSquare, hue: .violet, value: "82", unit: "%",
          state: KeelMetricState(words: "Behind", glyph: .warning, tone: .warn),
          delta: KeelMetricDelta(direction: .down, words: "-3", period: "in 4 weeks"))
      }
      KeelMetricTile(
        label: "Intake", glyph: .droplet, hue: .sky, value: "1,250",
        caption: "of 2,000 mL so far", size: .large,
        state: KeelMetricState(words: "750 mL to go")
      ) {
        VStack(spacing: tokens.space.s2) {
          KeelBarChart(buckets: week, goal: .atLeast(2_000), hue: .sky, words: words())
            .frame(width: 112, height: 44)
        }
      }
      KeelMetricTile(
        label: "Active · Mon to Sun", glyph: .heart, hue: .orange, value: "95",
        caption: "of 150 min so far", size: .large, state: KeelMetricState(words: "55 min to go")
      ) {
        EmptyView()
      } footer: {
        KeelGoalBar(
          value: 95, goal: 150, pace: 64, hue: .orange, title: "This week",
          summary: "95 of 150 so far.")
      }
      KeelMetricTile(label: "Nothing yet", hue: .slate, value: "–", unit: "kg")
    }
  }
}

struct LegendSheet: View {
  var body: some View {
    ChartSheet(title: "Legend marks") {
      KeelChartLegend([
        .init(.full(.sky), "Full"), .init(.light(.sky), "Light"), .init(.step(.sky, 0), "Step 0"),
        .init(.paused(.amber), "Paused"), .init(.ring(.amber), "Ring"), .init(.empty, "Empty"),
        .init(.gap, "Gap"), .init(.noEntry, "No entry"), .init(.notDue, "Not due"),
        .init(.open, "Open"), .init(.ramp(.lime), "Ramp"),
        .init(.goal, "Goal"), .init(.line(.teal), "Line"), .init(.dot(.slate), "Dot"),
        .init(.dotted(.slate), "Dotted"),
      ])
    }
  }
}
