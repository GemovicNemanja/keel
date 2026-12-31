import Accessibility
import Foundation
import KeelDesign
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelCharts

@Suite struct MoreGapsAndOpenPeriods {
  @Test func anOpenStackIsTwoStepsLighterInEveryCategory() {
    let full = KeelChartCategory(name: "Walk", hue: .fuchsia)
    let pale = KeelChartCategory(name: "Other", hue: .fuchsia, step: 1)
    #expect(segmentStep(full, open: false, steps: 5) == 4)
    #expect(segmentStep(full, open: true, steps: 5) == 2)
    #expect(segmentStep(pale, open: false, steps: 5) == 1)
    #expect(segmentStep(pale, open: true, steps: 5) == 0)
  }

  @MainActor @Test func aStackLeavesOutEmptyPartsAndSetsEachAHairlineAboveTheLast() {
    let segments = KeelStackedBarChart.segments([30, 0, 20, -5, 10], hairline: 1)
    #expect(segments.map(\.index) == [0, 2, 4])
    #expect(segments.map(\.low) == [0, 31, 51])
    #expect(segments.map(\.high) == [30, 50, 60])
    #expect(KeelStackedBarChart.segments([], hairline: 1).isEmpty)
    #expect(KeelStackedBucket(label: "", parts: nil).sum == nil)
    #expect(KeelStackedBucket(label: "", parts: [0, 0]).sum == 0)
  }

  @Test func theMarkedRangeIsTheFullHueAndAnOpenOneLighter() {
    #expect(rangeStep(.init(label: "", range: 1...2, isMarked: true), steps: 5) == 4)
    #expect(rangeStep(.init(label: "", range: 1...2), steps: 5) == 3)
    #expect(rangeStep(.init(label: "", range: 1...2, isOpen: true, isMarked: true), steps: 5) == 2)
  }

  @Test func anOpenDayWithNothingInItDrawsOnlyItsRing() {
    #expect(!drawsUnderRing(.noEntry) && !drawsUnderRing(.notDone) && !drawsUnderRing(.ahead))
    #expect(drawsUnderRing(.done) && drawsUnderRing(.skipped) && drawsUnderRing(.level(2)))
  }

  @MainActor @Test func aRowsBarFillsItsShareOfTheScaleAndARowWithNoValueNone() {
    let rows = KeelBarRows(rows: [], scale: 1...5, words: words())
    #expect(rows.fill(3) == 0.5)
    #expect(rows.fill(9) == 1 && rows.fill(0) == 0)
    #expect(rows.fill(nil) == 0)
  }
}

@MainActor @Suite struct MoreSummarySentences {
  @Test func stackedBarsReadOneSeriesACategoryWithGapsAndSoFar() throws {
    let summary = "Averaged 144 min a week over the 10 full weeks."
    let chart = KeelStackedBarChart(
      buckets: weeksByKind, categories: kinds, goal: .atLeast(150), words: words(summary))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == summary && descriptor.title == "Intake a day")
    #expect(descriptor.series.map(\.name) == kinds.map(\.name))
    let walk = try #require(descriptor.series.first).dataPoints
    #expect(walk.count == weeksByKind.count)
    #expect(walk[4].yValue == nil && walk[4].label == "No entry")
    #expect(walk[11].label == "So far")
    #expect(walk[0].yValue?.__number == 50)
    // A week with only its first kind has no value for the others, not a zero.
    #expect(descriptor.series[1].dataPoints[5].yValue == nil)
    #expect(descriptor.yAxis?.gridlinePositions == [150])
    #expect(descriptor.yAxis?.range.lowerBound == 0)
  }

  @Test func rangeBarsReadEachSpansStartAndEndAndTheirGaps() throws {
    let chart = KeelRangeChart(
      buckets: nights, domain: 240...900,
      ticks: [.init(value: 240, label: "22:00"), .init(value: 360, label: "00:00")], hue: .teal,
      words: words("12 of 14 nights logged."))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "12 of 14 nights logged.")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points[2].yValue == nil && points[2].label == "No entry")
    let first = try #require(nights[0].range)
    #expect(points[0].yValue?.__number == first.lowerBound)
    #expect(points[0].__additionalValues.map(\.__number) == [first.upperBound])
    #expect(descriptor.yAxis?.range == 240...900)
    // Only the ticks inside the axis are grid lines.
    #expect(descriptor.yAxis?.gridlinePositions == [360])
  }

  @Test func aDotStripReadsItsValuesAndTheBandsEdges() throws {
    let strip = KeelDotStrip(
      points: [.init(label: "Mon", value: 310), .init(label: "Tue", value: nil)], band: 300...360,
      domain: 270...420, hue: .teal, words: words("Within the window on 1 of 1 nights."))
    let descriptor = strip.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "Within the window on 1 of 1 nights.")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points[1].yValue == nil && points[1].label == "No entry")
    #expect(descriptor.yAxis?.gridlinePositions == [300, 360])
  }

  @Test func aWeekStripReadsARowATrackerAndTheOpenDay() throws {
    let strip = KeelWeekStrip(
      title: "This week", dayLabels: ["M", "T"], markedDay: 1,
      rows: [
        .init(
          name: "Water", hue: .sky, days: [cell(.done), cell(.noEntry, open: true)], count: "1 of 2"
        ),
        .init(name: "Walk", hue: .fuchsia, days: [cell(.notDone), cell(.notDue)], count: "0 of 1"),
      ], words: words("Water on 1 of 2 days."))
    let descriptor = strip.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "Water on 1 of 2 days.")
    #expect(descriptor.series.map(\.name) == ["Water", "Walk"])
    #expect(descriptor.series[0].dataPoints.map { $0.yValue?.__number } == [1, nil])
    #expect(descriptor.series[1].dataPoints.map { $0.yValue?.__number } == [0, nil])
    #expect(descriptor.series[0].dataPoints[1].label == "So far")
  }

  @Test func aDayRowSaysEachDaysStateAndBarRowsTheirWords() throws {
    let row = KeelDayRow(
      days: [
        .init(state: .done, spokenLabel: "Monday", stateWord: "Done"),
        .init(state: .outside, spokenLabel: "Tuesday", stateWord: ""),
        .init(state: .ahead, spokenLabel: "Wednesday", stateWord: "To come"),
      ], labels: ["Mon", "Tue", "Wed"], hue: .lime, words: words("Done Monday."))
    let days = row.descriptor.makeChartDescriptor()
    #expect(days.summary == "Done Monday.")
    #expect(try #require(days.series.first).dataPoints.map(\.label) == ["Done", "To come"])

    let rows = KeelBarRows(
      rows: [
        .init(name: "Last 30 days", value: 1, detail: "100%", hue: .lime),
        .init(name: "Before", value: nil, detail: "no entries", hue: .lime),
      ], scale: 0...1, words: words("Done on every due day."))
    let read = rows.descriptor.makeChartDescriptor()
    #expect(read.summary == "Done on every due day.")
    let points = try #require(read.series.first).dataPoints
    #expect(points.map(\.label) == ["100%", "no entries"])
    #expect(points[1].yValue == nil)
  }
}

/// The new charts' gaps on screen, read back pixel by pixel under Keel's default design.
@MainActor @Suite struct MoreChartsDrawn {
  func pixel(_ snapshot: Snapshot, _ x: Double, _ y: Double) -> [UInt8]? {
    snapshot.pixel(
      x: Int(Double(snapshot.pixelsWide) * x), y: Int(Double(snapshot.pixelsHigh) * y))
  }

  func near(_ pixel: [UInt8]?, _ color: DesignColor, tolerance: Int = 3) -> Bool {
    let expected = [color.red, color.green, color.blue, UInt8((color.alpha * 255).rounded())]
    guard let pixel, pixel.count == 4 else { return false }
    return zip(pixel, expected).allSatisfy { abs(Int($0) - Int($1)) <= tolerance }
  }

  @Test func aStackedGapAndARangeGapAreEmptySlotsTheChartsHeight() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    let stacked = KeelStackedBarChart(
      buckets: [.init(label: "", parts: [5, 5]), .init(label: "", parts: nil)],
      categories: [.init(name: "A", hue: .sky), .init(name: "B", hue: .violet)], words: words()
    )
    .frame(width: 60, height: 60).keelDesign()
    let bars = try OffscreenRenderer.render(stacked, appearance: .light)
    #expect(near(pixel(bars, 0.25, 0.9), tokens.data.hue(.sky)))
    #expect(near(pixel(bars, 0.75, 0.1), tokens.data.missing))
    #expect(near(pixel(bars, 0.75, 0.9), tokens.data.missing))

    let ranges = KeelRangeChart(
      buckets: [.init(label: "", range: 4...6), .init(label: "", range: nil)], domain: 0...10,
      hue: .teal, words: words()
    )
    .frame(width: 60, height: 60).keelDesign()
    let spans = try OffscreenRenderer.render(ranges, appearance: .light)
    #expect(pixel(spans, 0.25, 0.1)?.last == 0)
    #expect(near(pixel(spans, 0.75, 0.1), tokens.data.missing))
  }
}
