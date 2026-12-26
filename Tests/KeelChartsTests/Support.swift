import Foundation
import KeelDesignConfig
import SwiftUI

@testable import KeelCharts

/// The words of a test chart, its summary given.
func words(_ summary: String = "Averaged 2,070 over the 26 logged days.") -> KeelChartWords {
  KeelChartWords(
    title: "Intake a day", summary: summary, categoryAxis: "Day", valueAxis: "Millilitres",
    noEntry: "No entry", soFar: "So far", value: { "\(Int($0)) mL" })
}

/// Seven days ending today: a gap on the third, a logged zero on the fifth, today open and marked.
let week: [KeelChartBucket] = [
  .init(label: "T", value: 1_900, spokenLabel: "Thursday"),
  .init(label: "F", value: 2_200, spokenLabel: "Friday"),
  .init(label: "S", value: nil, spokenLabel: "Saturday"),
  .init(label: "S", value: 2_050, spokenLabel: "Sunday"),
  .init(label: "M", value: 0, spokenLabel: "Monday"),
  .init(label: "T", value: 2_300, spokenLabel: "Tuesday"),
  .init(label: "W", value: 1_250, isOpen: true, isMarked: true, spokenLabel: "Wednesday"),
]

/// Thirty days with three gaps, today open and marked.
let month: [KeelChartBucket] = (0..<30).map { day in
  let gaps: Set<Int> = [6, 13, 20]
  let value: Double? = gaps.contains(day) ? nil : 1_600 + Double((day * 37) % 700)
  let label = day == 0 ? "17 Nov" : day == 14 ? "1 Dec" : day == 29 ? "Today" : ""
  return KeelChartBucket(
    label: label, value: day == 29 ? 1_250 : value, isOpen: day == 29, isMarked: day == 29,
    spokenLabel: "Day \(day + 1)")
}

/// Ninety readings drifting down, with a nine-day stretch with none, and their trend.
let readings: [KeelChartBucket] = (0..<90).map { day in
  let missing = (40..<49).contains(day) || day % 3 == 1
  let base = 82.5 - Double(day) * 0.025
  let wobble = Double((day * 53) % 11) / 10 - 0.5
  let label = day == 10 ? "Oct" : day == 41 ? "Nov" : day == 71 ? "Dec" : ""
  return KeelChartBucket(
    label: label, value: missing ? nil : base + wobble, isMarked: day == 89,
    spokenLabel: "Day \(day + 1)")
}

/// The readings' smoothed trend: none across the stretch with no readings.
let trend: [Double?] = (0..<90).map { day in
  (40..<49).contains(day) ? nil : 82.5 - Double(day) * 0.025
}
