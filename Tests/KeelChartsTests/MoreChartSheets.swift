import KeelDesign
import KeelDesignConfig
import SwiftUI

@testable import KeelCharts

// The second set of sheets: stacked bars, ranges and dot strips, week strips, streaks, bar rows and
// the consistency tile, each in every state.

/// Twelve weeks of minutes by kind, in steps of one hue: a gap, a week with one kind, this week
/// open and marked.
let kinds: [KeelChartCategory] = [
  .init(name: "Walk", hue: .orange), .init(name: "Run", hue: .orange, step: 3),
  .init(name: "Gym", hue: .orange, step: 2), .init(name: "Other", hue: .orange, step: 1),
]

let weeksByKind: [KeelStackedBucket] = (0..<12).map { week in
  let label =
    week == 0 ? "29 Sep" : week == 4 ? "27 Oct" : week == 8 ? "24 Nov" : week == 11 ? "This wk" : ""
  if week == 4 { return KeelStackedBucket(label: label, parts: nil, spokenLabel: "Week \(week)") }
  if week == 5 { return KeelStackedBucket(label: label, parts: [40], spokenLabel: "Week \(week)") }
  let walk = 50 + Double((week * 23) % 60)
  let parts = [
    walk, 40 + Double((week * 17) % 30), Double((week * 13) % 50), week % 3 == 0 ? 20 : 0,
  ]
  return KeelStackedBucket(
    label: label, parts: week == 11 ? [0, 55, 40, 0] : parts, isOpen: week == 11,
    isMarked: week == 11, spokenLabel: "Week \(week)")
}

/// Fourteen nights from bedtime to waking, as minutes after 18:00: two with no entry, last night
/// marked.
let nights: [KeelRangeBucket] = (0..<14).map { night in
  let label = night == 0 ? "Thu 3" : night == 6 ? "Wed 9" : night == 13 ? "Last night" : ""
  if night == 2 || night == 10 {
    return KeelRangeBucket(label: label, range: nil, spokenLabel: "Night \(night)")
  }
  let bed = 330 + Double((night * 29) % 80)
  let wake = 750 + Double((night * 41) % 90)
  return KeelRangeBucket(
    label: label, range: bed...wake, isMarked: night == 13, spokenLabel: "Night \(night)")
}

func cell(_ state: KeelCalendarCell.State, open: Bool = false) -> KeelCalendarCell {
  KeelCalendarCell(state: state, isOpen: open, spokenLabel: "Day", stateWord: "\(state)")
}

struct StackedSheet: View {
  var body: some View {
    ChartSheet(title: "Stacked bars") {
      Panel(
        label: "Minutes a week, by kind: steps of one hue, a goal, a gap, this week so far",
        summary:
          "Averaged 144 min a week over the 10 full weeks; the week of 27 Oct has no entries."
      ) {
        KeelStackedBarChart(
          buckets: weeksByKind, categories: kinds, goal: .atLeast(150), words: words()
        )
        .frame(height: 110)
        KeelChartLegend(
          kinds.map { .init($0.step.map { .step(.orange, $0) } ?? .full(.orange), $0.name) }
            + [.init(.goal, "Goal 150")])
      }
      Panel(
        label: "By format: a hue each, totals above, a gap",
        summary: "1,885 minutes over 7 logged weeks; the week of 17 Nov has no entries."
      ) {
        let formats: [KeelChartCategory] = [
          .init(name: "Print", hue: .violet), .init(name: "Ebook", hue: .sky),
          .init(name: "Audio", hue: .pink),
        ]
        KeelStackedBarChart(
          buckets: [
            .init(label: "20 Oct", parts: [110, 60, 100], total: "270"),
            .init(label: "27 Oct", parts: [90, 70, 55], total: "215"),
            .init(label: "3 Nov", parts: [130, 40, 80], total: "250"),
            .init(label: "10 Nov", parts: [70, 110, 65], total: "245"),
            .init(label: "17 Nov", parts: nil, total: "\u{2013}"),
            .init(label: "24 Nov", parts: [140, 75, 80], total: "295"),
            .init(label: "1 Dec", parts: [120, 75, 120], total: "315"),
            .init(
              label: "This wk", parts: [130, 80, 85], total: "295", isOpen: true, isMarked: true),
          ], categories: formats, words: words()
        )
        .frame(height: 140)
        KeelChartLegend(formats.map { .init(.full($0.hue), $0.name) })
      }
    }
  }
}

struct RangeSheet: View {
  var body: some View {
    ChartSheet(title: "Ranges and dot strips") {
      Panel(
        label: "Bedtime to wake: two gaps, last night marked",
        summary: "12 of 14 nights logged; the two nights with no entry stay empty."
      ) {
        KeelRangeChart(
          buckets: nights, domain: 240...900,
          ticks: [
            .init(value: 240, label: "22:00"), .init(value: 360, label: "00:00"),
            .init(value: 720, label: "06:00"), .init(value: 900, label: "09:00"),
          ], hue: .teal, words: words()
        )
        .frame(height: 130)
      }
      Panel(
        label: "How regular: a usual window, the last night ringed",
        summary: "Bedtime ranged 1 h 20 m and was within 30 min of 23:30 on 5 nights."
      ) {
        KeelDotStrip(
          points: [310, 330, 335, 295, 325, nil, 340, 400].enumerated().map {
            KeelChartBucket(label: "", value: $0.element, isMarked: $0.offset == 7 - 1)
          },
          band: 300...360, domain: 270...420,
          ticks: [
            .init(value: 270, label: "22:30"), .init(value: 330, label: "23:30"),
            .init(value: 390, label: "00:30"),
          ], hue: .teal, words: words()
        )
      }
    }
  }
}

struct WeekSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Week strips") {
      Panel(
        label: "Several trackers: every state",
        summary: "Water on 6 of 7 days; Swim on 2 of its 3 due days."
      ) {
        KeelWeekStrip(
          title: "This week", dayLabels: ["M", "T", "W", "T", "F", "S", "S"], markedDay: 6,
          rows: [
            .init(
              name: "Water", hue: .sky,
              days: [.done, .done, .done, .done, .done, .level(2)].map { cell($0) }
                + [cell(.noEntry, open: true)], count: "6 of 7"),
            .init(
              name: "Read 20 pages", hue: .violet,
              days: [.done, .done, .noEntry, .done, .done, .done].map { cell($0) }
                + [cell(.noEntry, open: true)], count: "5 of 7"),
            .init(
              name: "Swim", hue: .orange,
              days: [.done, .notDue, .done, .notDue, .skipped, .notDue].map { cell($0) }
                + [cell(.noEntry, open: true)], count: "2 of 3"),
            .init(
              name: "Vitamins", hue: .lime, days: Array(repeating: cell(.done), count: 7),
              count: "7 of 7"),
            .init(
              name: "Meditate", hue: .teal,
              days: [.done, .notDone, .done, .done, .notDone, .done].map { cell($0) }
                + [cell(.done, open: true)], count: "4 of 7"),
          ], words: words()
        )
        KeelChartLegend([
          .init(.full(.slate), "Done"), .init(.empty, "Not done"), .init(.noEntry, "No entry"),
          .init(.notDue, "Not due"),
        ])
      }
      Panel(
        label: "One tracker's week: done, today open, days to come, not due",
        summary: "Done Monday and Tuesday; today is still open."
      ) {
        KeelDayRow(
          days: [.done, .done].map { cell($0) } + [cell(.notDone, open: true)]
            + [.ahead, .ahead, .notDue, .notDue].map { cell($0) },
          labels: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], hue: .amber, words: words())
        KeelDayRow(
          days: [.skipped, .paused, .noEntry, .level(2), .done, .notDone].map { cell($0) }
            + [cell(.done, open: true)],
          labels: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], hue: .amber, words: words())
      }
    }
  }
}

struct StreakSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Streaks") {
      Panel(label: "Badges: a run, and one that needs an entry today", summary: "41 days.") {
        KeelStreakBadge(count: "41 days", detail: "2 freezes left", hue: .orange)
        KeelStreakBadge(
          count: "41 days", detail: "2 freezes left", notice: "At risk \u{00B7} log by 23:59",
          hue: .amber)
        KeelStreakBadge(count: "6 weeks", hue: .teal)
      }
      Panel(
        label: "Current and best, then every run kept after a miss",
        summary:
          "Two skips didn\u{2019}t break the current run; the paused fortnight didn\u{2019}t break the summer one."
      ) {
        HStack(spacing: tokens.space.s8) {
          KeelStreakTile(
            title: "Current", value: "26", caption: "due days in a row\nsince Fri 6 Nov",
            glyph: .flame, hue: .amber)
          KeelStreakTile(
            title: "Best", value: "27", caption: "due days in a row\n3 Mar to 10 Apr", hue: .amber)
        }
        KeelStreakRuns(
          runs: [
            .init(range: 0...7, kind: .earlier), .init(range: 9...21, kind: .best),
            .init(range: 22...29, kind: .earlier), .init(range: 30...41, kind: .earlier),
            .init(range: 52...60, kind: .earlier), .init(range: 61...76, kind: .paused),
            .init(range: 77...92, kind: .earlier), .init(range: 96...100, kind: .earlier),
            .init(range: 101...113, kind: .current),
          ], span: 0...116,
          ticks: [
            .init(value: 0, label: "Feb"), .init(value: 20, label: "Apr"),
            .init(value: 40, label: "Jun"), .init(value: 60, label: "Aug"),
            .init(value: 80, label: "Oct"), .init(value: 100, label: "Dec"),
          ], hue: .amber, title: "Every run this year, kept after a miss", summary: "")
      }
    }
  }
}

struct RowsSheet: View {
  var body: some View {
    ChartSheet(title: "Bar rows and consistency") {
      Panel(
        label: "Stacked rows: two periods",
        summary: "Skipped and paused days aren\u{2019}t due, so they\u{2019}re left out."
      ) {
        KeelBarRows(
          rows: [
            .init(
              name: "Last 30 days", value: 1, detail: "100%",
              caption: "20 of 20 due days \u{00B7} 2 skipped", hue: .amber),
            .init(
              name: "Last 90 days", value: 0.88, detail: "88%",
              caption: "53 of 60 due days \u{00B7} 4 skipped", hue: .amber),
          ], scale: 0...1, words: words())
      }
      Panel(
        label: "Set beside each other on a scale; a row with no value",
        summary: "On the 46 days tagged you averaged 3.9; on the other 262 days, 3.5."
      ) {
        KeelBarRows(
          rows: [
            .init(name: "Tagged", value: 3.9, detail: "avg 3.9 \u{00B7} 46 days", hue: .lime),
            .init(
              name: "Other logged days", value: 3.5, detail: "avg 3.5 \u{00B7} 262 days",
              hue: .lime, step: 2),
            .init(name: "Before you started", value: nil, detail: "no entries", hue: .lime),
          ], scale: 1...5,
          ticks: (1...5).map { KeelChartTick(value: Double($0), label: "\($0)") }, words: words())
      }
      Panel(label: "Inline rows: a row a weekday", summary: "Friday is done most often.") {
        KeelBarRows(
          rows: [
            ("Mon", 0.93, "93% \u{00B7} 38 of 41"), ("Tue", 0.93, "93% \u{00B7} 39 of 42"),
            ("Wed", 0.92, "92% \u{00B7} 34 of 37"), ("Thu", 0.88, "88% \u{00B7} 35 of 40"),
            ("Fri", 0.95, "95% \u{00B7} 41 of 43"),
          ].map {
            KeelBarRow(name: $0.0, value: $0.1, detail: $0.2, hue: .amber)
          }, scale: 0...1, layout: .inline, words: words())
      }
      KeelConsistencyTile(
        label: "Meditate \u{00B7} consistency", glyph: .crescent, hue: .teal, value: "82%",
        delta: KeelMetricDelta(direction: .up, words: "+6", period: "in 4 wks"),
        trend: [62, 64, 68, 66, 70, 69, 73, 72, 76, 75, 78, 82].map {
          KeelChartBucket(label: "", value: $0)
        },
        sentence:
          "You meditated on 23 of the last 28 days. Missed days lower the score gently; they don\u{2019}t reset it.",
        words: words()
      )
      .frame(width: 172)
    }
  }
}
