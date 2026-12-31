import KeelDesign
import KeelDesignConfig
import SwiftUI

@testable import KeelCharts

// The third set of sheets: grouped bars, count circles and the segment meter, dot rows, and bars
// with a line over them, each in every state.

/// Two kinds, one hue's full step and a lighter one.
let pairs: [KeelChartCategory] = [
  .init(name: "First kind", hue: .violet), .init(name: "Second kind", hue: .violet, step: 2),
]

/// Six months of days with each kind, the days logged under each month, this month open.
let months: [KeelGroupedBucket] = [
  .init(label: "Jul", detail: "28/31", values: [6, 2]),
  .init(label: "Aug", detail: "30/31", values: [9, 4]),
  .init(label: "Sep", detail: "27/30", values: [5, 3]),
  .init(label: "Oct", detail: "29/31", values: [7, 6]),
  .init(label: "Nov", detail: "26/30", values: [4, 8]),
  .init(label: "Dec", detail: "14/16", values: [3, 5], isOpen: true),
]

/// A week of counts: zeros, a day with no entry, today open at zero and marked.
let counts: [KeelChartBucket] = [
  .init(label: "Thu", value: 0, spokenLabel: "Thursday"),
  .init(label: "Fri", value: 2, spokenLabel: "Friday"),
  .init(label: "Sat", value: 3, spokenLabel: "Saturday"),
  .init(label: "Sun", value: 0, spokenLabel: "Sunday"),
  .init(label: "Mon", value: nil, spokenLabel: "Monday"),
  .init(label: "Tue", value: 0, spokenLabel: "Tuesday"),
  .init(label: "Today", value: 0, isOpen: true, isMarked: true, spokenLabel: "Today"),
]

/// A week of the day's last entry, in minutes after midnight: a day with none, today so far.
let lastTimes: [KeelDotRow] = [
  .init(label: "Thu", value: 920, words: "15:20"),
  .init(label: "Fri", value: 1_005, words: "16:45"),
  .init(label: "Sat", value: 1_050, words: "17:30"),
  .init(label: "Sun", value: 790, words: "13:10"),
  .init(label: "Mon", value: nil, words: "no entry"),
  .init(label: "Tue", value: 880, words: "14:40"),
  .init(label: "Today", value: 630, words: "10:30 so far", isOpen: true, isMarked: true),
]

let dayTicks: [KeelChartTick] = [
  .init(value: 360, label: "06:00"), .init(value: 720, label: "12:00"),
  .init(value: 1_080, label: "18:00"), .init(value: 1_440, label: "24:00"),
]

/// Fourteen nights of hours with two gaps, and the app's running average from the fifth night.
let hours: [KeelChartBucket] = [
  7.6, 7.9, nil, 7.6, 7.3, 7.5, 7.0, 7.4, 7.5, nil, 7.9, 7.5, 7.4, 7.3,
].enumerated().map {
  KeelChartBucket(label: "", value: $0.element, spokenLabel: "Night \($0.offset)")
}

let average: [Double?] = [nil, nil, nil, nil, 7.6, 7.6, 7.5, 7.5, 7.4, 7.4, 7.5, 7.5, 7.5, 7.6]

/// Another tracker's ratings, 1 to 5, beside the hours: a day with none.
let ratings: [Double?] = [4, 4, 3, 4, 4, 3, 4, 4, 3, nil, 4, 5, 3, 4]

struct GroupedSheet: View {
  var body: some View {
    ChartSheet(title: "Grouped bars") {
      Panel(
        label: "Days with each kind, a month: the days logged under each, this month so far",
        summary:
          "The first kind on 4 of 26 logged days in November, down from 9 of 30 in August."
      ) {
        KeelGroupedBarChart(buckets: months, series: pairs, words: words())
          .frame(height: 110)
        KeelChartLegend(
          [.init(.full(.violet), "First kind"), .init(.step(.violet, 2), "Second kind")]
            + [.init(.gap, "No entry")])
      }
      Panel(
        label: "A kind with no entry, a month with none, a logged zero, three kinds, a goal",
        summary: "May has no entries; the third kind was logged as none in April."
      ) {
        KeelGroupedBarChart(
          buckets: [
            .init(label: "Mar", values: [4, 6, 2]),
            .init(label: "Apr", values: [5, nil, 0]),
            .init(label: "May", values: [nil, nil, nil]),
            .init(label: "Jun", values: [7, 3, 5], isMarked: true),
          ],
          series: [
            .init(name: "One", hue: .sky), .init(name: "Two", hue: .pink),
            .init(name: "Three", hue: .lime),
          ], goal: .atMost(6), words: words()
        )
        .frame(height: 100)
      }
    }
  }
}

struct CountSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "Count circles and the segment meter") {
      Panel(
        label: "Counts a day: zeros ringed, a day with no entry, today open at zero",
        summary: "None on 3 of the 5 full days logged, and so far today; Monday has no entry."
      ) {
        KeelCountCircles(buckets: counts, hue: .lime, count: { "\(Int($0))" }, words: words())
      }
      Panel(label: "Today open with a count so far", summary: "2 so far today.") {
        KeelCountCircles(
          buckets: Array(counts.dropLast())
            + [.init(label: "Today", value: 2, isOpen: true, isMarked: true)],
          hue: .lime, count: { "\(Int($0))" }, words: words())
      }
      HStack(alignment: .top, spacing: tokens.space.s8) {
        KeelMetricTile(label: "First kind", hue: .violet, value: "4", caption: "of 10") {
          EmptyView()
        } footer: {
          KeelSegmentMeter(
            value: 4, scale: 0...10, segments: 10, hue: .violet, title: "First kind",
            summary: "Rated 4 of 10.")
        }
        KeelMetricTile(label: "Second kind", hue: .violet, value: "\u{2014}", caption: "none") {
          EmptyView()
        } footer: {
          KeelSegmentMeter(
            value: nil, scale: 0...10, segments: 10, hue: .violet, title: "Second kind",
            summary: "No entry today.")
        }
      }
      KeelMetricTile(label: "Open", hue: .violet, value: "7", caption: "of 10 so far") {
        EmptyView()
      } footer: {
        KeelSegmentMeter(
          value: 7, scale: 0...10, segments: 10, isOpen: true, hue: .violet, title: "Open",
          summary: "7 of 10 so far.")
      }
    }
  }
}

struct DotRowsSheet: View {
  var body: some View {
    ChartSheet(title: "Dot rows") {
      Panel(
        label: "The day's last entry: a day with none, today so far",
        summary: "Usually around 15:20 (the middle of 5 logged days); the latest 17:30 on Saturday."
      ) {
        KeelDotRows(
          rows: lastTimes, domain: 360...1_440, ticks: dayTicks, hue: .lime, words: words())
      }
    }
  }
}

struct BarLineSheet: View {
  var body: some View {
    ChartSheet(title: "Bars with a line") {
      Panel(
        label: "Each night under the app's average, a goal, two gaps",
        summary: "Averaged 7 h 40 m over 12 of 14 nights; the average starts once a week holds 4."
      ) {
        KeelBarLineChart(
          buckets: hours, barName: "Each night", hue: .teal,
          line: .init(
            name: "Average", values: average, hue: .teal, dots: .last, value: { "\($0) h" }),
          goal: .atLeast(8), words: words()
        )
        .frame(height: 64)
        KeelChartLegend([
          .init(.step(.teal, 1), "Each night"), .init(.line(.teal), "Average"),
          .init(.goal, "Goal 8 h"),
        ])
      }
      Panel(
        label: "Another tracker's line beside the bars, on its own axis, breaking at a gap",
        summary: "Shown side by side, never as a score; it doesn\u{2019}t show cause."
      ) {
        KeelBarLineChart(
          buckets: hours, barName: "Hours", hue: .teal,
          line: .init(
            name: "Rating", values: ratings, hue: .lime, domain: 0.5...5.5,
            value: { "\(Int($0)) of 5" }), words: words()
        )
        .frame(height: 64)
        KeelChartLegend([.init(.line(.lime), "Rating"), .init(.step(.teal, 1), "Hours")])
      }
      Panel(label: "Days with labels, today open and marked", summary: "So far today.") {
        KeelBarLineChart(
          buckets: week, barName: "Each day", hue: .sky,
          line: .init(
            name: "Average", values: [nil, nil, nil, 2_050, 1_540, 1_640, 1_550], hue: .sky,
            dots: .last, value: { "\(Int($0))" }), words: words()
        )
        .frame(height: 80)
      }
    }
  }
}

/// The colours that carry a state, in every hue: a limit passed on a track and a ring, and grouped
/// bars of one hue's steps with this month so far, marked and not.
struct ColourSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    ChartSheet(title: "States in every hue") {
      Panel(
        label: "At most: at the limit, then over it, in every hue",
        summary: "4 of 4, then 5 of 4: the track breaks at the limit's tick."
      ) {
        ForEach(DataHue.allCases, id: \.self) { hue in
          HStack(spacing: tokens.space.s8) {
            Text(verbatim: hue.rawValue).keelType(.section)
              .foregroundStyle(Color(tokens.color.muted))
              .frame(width: 44, alignment: .leading)
            KeelGoalBar(value: 4, goal: 4, kind: .atMost, hue: hue, title: "", summary: "")
            KeelGoalBar(value: 5, goal: 4, kind: .atMost, hue: hue, title: "", summary: "")
          }
        }
      }
      Panel(label: "Rings over a limit, in every hue", summary: "5 of 4 in each.") {
        ForEach([0, 4, 8], id: \.self) { first in
          HStack(spacing: tokens.space.s16) {
            ForEach(Array(tokens.data.hueOrder.dropFirst(first).prefix(4)), id: \.self) { hue in
              KeelGoalRing(
                value: 5, goal: 4, kind: .atMost, hue: hue, diameter: 64, valueText: "5",
                caption: "of 4", title: "", summary: "")
            }
          }
        }
      }
      Panel(
        label: "One hue's two steps, this month so far; in violet also marked",
        summary: "December is hatched over each kind's own colour."
      ) {
        ForEach([0, 4, 8], id: \.self) { first in
          HStack(spacing: tokens.space.s12) {
            ForEach(Array(tokens.data.hueOrder.dropFirst(first).prefix(4)), id: \.self) { hue in
              KeelGroupedBarChart(
                buckets: [
                  .init(label: "Nov", values: [4, 8]),
                  .init(label: "Dec", values: [3, 5], isOpen: true, isMarked: hue == .violet),
                ],
                series: [
                  .init(name: "First", hue: hue), .init(name: "Second", hue: hue, step: 2),
                ], words: words()
              )
              .frame(height: 72)
            }
          }
        }
      }
    }
  }
}
