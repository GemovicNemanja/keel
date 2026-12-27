import Accessibility
import Foundation
import KeelDesign
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelCharts

@MainActor @Suite struct LastGapsAndOpenPeriods {
  @Test func groupedBarsSitSideBySideInsideTheirSlotAndKeepAGapAsNoValue() {
    let bars = KeelGroupedBarChart.bars(
      [.init(label: "", values: [4, nil]), .init(label: "", values: [0])], series: 2,
      between: 0.2, inner: 0.1)
    #expect(bars.count == 4)
    #expect(bars.map(\.bucket) == [0, 0, 1, 1] && bars.map(\.series) == [0, 1, 0, 1])
    // A group fills its slot less the space between groups, its two bars less the space inside.
    #expect(abs(bars[0].start - -0.4) < 1e-9 && abs(bars[1].end - 0.4) < 1e-9)
    #expect(abs((bars[1].start - bars[0].end) - 0.1) < 1e-9)
    #expect(abs((bars[0].end - bars[0].start) - (bars[1].end - bars[1].start)) < 1e-9)
    // A series with no entry is nil, never zero; a series the bucket doesn't list is nil too.
    #expect(bars[1].value == nil && bars[2].value == 0 && bars[3].value == nil)
    #expect(KeelGroupedBarChart.bars([], series: 2, between: 0.2, inner: 0.1).isEmpty)
    #expect(KeelGroupedBarChart.bars(months, series: 0, between: 0.2, inner: 0.1).isEmpty)
    #expect(KeelGroupedBucket(label: "", values: [nil, nil]).isEmpty)
    #expect(!KeelGroupedBucket(label: "", values: [nil, 0]).isEmpty)
  }

  @Test func aCountOfZeroIsARingAGapHasNoNumberAndAnOpenCountIsLighter() {
    #expect(CountShape(.init(label: "", value: nil)) == .gap)
    #expect(CountShape(.init(label: "", value: 0)) == .zero)
    #expect(CountShape(.init(label: "", value: 0, isOpen: true)) == .zero)
    #expect(CountShape(.init(label: "", value: 2)) == .filled(light: false))
    #expect(CountShape(.init(label: "", value: 2, isOpen: true)) == .filled(light: true))
  }

  @Test func aMeterFillsItsShareOfTheScaleAndNothingWithNoValue() {
    #expect(KeelSegmentMeter.filled(4, scale: 0...10, segments: 10) == 4)
    #expect(KeelSegmentMeter.filled(3, scale: 1...5, segments: 4) == 2)
    #expect(KeelSegmentMeter.filled(0, scale: 0...10, segments: 10) == 0)
    #expect(KeelSegmentMeter.filled(nil, scale: 0...10, segments: 10) == 0)
    #expect(KeelSegmentMeter.filled(14, scale: 0...10, segments: 10) == 10)
    #expect(KeelSegmentMeter.filled(-2, scale: 0...10, segments: 10) == 0)
    #expect(KeelSegmentMeter.filled(4, scale: 5...5, segments: 10) == 0)
  }

  @Test func aLineOnItsOwnAxisSpansTheBarsAndOneOnTheBarsAxisKeepsItsValues() {
    let own = KeelBarLineChart(
      buckets: hours, barName: "Hours", hue: .teal,
      line: .init(name: "Rating", values: ratings, hue: .lime, domain: 1...5, value: { "\($0)" }),
      words: words())
    #expect(own.place(1) == 0)
    #expect(abs(own.place(5) - own.top) < 1e-9)
    #expect(abs(own.place(3) - own.top / 2) < 1e-9)
    // The bars' axis holds the bars and the goal, never the other line's values.
    #expect(abs(own.top - 7.9 * 1.15) < 1e-9)

    let shared = KeelBarLineChart(
      buckets: hours, barName: "Hours", hue: .teal,
      line: .init(name: "Average", values: [12], hue: .teal, dots: .last, value: { "\($0)" }),
      goal: .atLeast(8), words: words())
    #expect(shared.place(7.5) == 7.5)
    // On the bars' axis the line's values reach the axis's top too.
    #expect(abs(shared.top - 12 * 1.15) < 1e-9)
  }
}

@MainActor @Suite struct LastSummarySentences {
  @Test func groupedBarsReadOneSeriesEachWithGapsAndSoFar() throws {
    let summary = "The first kind on 4 of 26 logged days in November."
    let buckets = months + [.init(label: "Jan", values: [nil, nil])]
    let chart = KeelGroupedBarChart(
      buckets: buckets, series: pairs, goal: .atMost(10), words: words(summary))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == summary && descriptor.title == "Intake a day")
    #expect(descriptor.series.map(\.name) == pairs.map(\.name))
    let first = try #require(descriptor.series.first).dataPoints
    #expect(first.count == buckets.count)
    #expect(first[0].yValue?.__number == 6)
    #expect(first[5].label == "So far")
    #expect(first[6].yValue == nil && first[6].label == "No entry")
    #expect(descriptor.yAxis?.gridlinePositions == [10])
    #expect(descriptor.yAxis?.range.lowerBound == 0)
  }

  @Test func countCirclesReadEachCountTheirGapAndTodaySoFar() throws {
    let chart = KeelCountCircles(
      buckets: counts, hue: .amber, count: { "\(Int($0))" },
      words: words("None on 3 of the 5 full days logged."))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "None on 3 of the 5 full days logged.")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points.map { $0.yValue?.__number } == [0, 2, 3, 0, nil, 0, 0])
    #expect(points[4].label == "No entry" && points[6].label == "So far")
    #expect(points[0].label == nil)
  }

  @Test func dotRowsReadEachValueOnTheirAxisAndTheirGap() throws {
    let rows = KeelDotRows(
      rows: lastTimes, domain: 360...1_440, ticks: dayTicks, hue: .amber,
      words: words("Usually around 15:20."))
    let descriptor = rows.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "Usually around 15:20.")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points.count == lastTimes.count)
    #expect(points[0].yValue?.__number == 920)
    #expect(points[4].yValue == nil && points[4].label == "No entry")
    #expect(points[6].label == "So far")
    #expect(descriptor.yAxis?.range == 360...1_440)
    // Grid lines stand only at the ticks inside the axis.
    #expect(rows.innerTicks.map(\.value) == [720, 1_080])
  }

  @Test func barsWithALineReadBothSeriesAndALineOnItsOwnAxisInItsOwnWords() throws {
    let chart = KeelBarLineChart(
      buckets: hours, barName: "Hours", hue: .teal,
      line: .init(
        name: "Rating", values: ratings, hue: .lime, domain: 0.5...5.5,
        value: { "\(Int($0)) of 5" }), goal: .atLeast(8), words: words("Side by side."))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "Side by side.")
    #expect(descriptor.series.map(\.name) == ["Hours", "Rating"])
    let bars = descriptor.series[0].dataPoints
    #expect(bars[2].yValue == nil && bars[2].label == "No entry")
    #expect(bars[0].yValue?.__number == 7.6)
    let line = descriptor.series[1].dataPoints
    #expect(line[0].yValue?.__number == 4 && line[0].label == "4 of 5")
    #expect(line[9].yValue == nil && line[9].label == "No entry")
    #expect(descriptor.yAxis?.gridlinePositions == [8])

    let average = KeelBarLineChart(
      buckets: hours, barName: "Each night", hue: .teal,
      line: .init(
        name: "Average", values: [nil, 7.6], hue: .teal, dots: .last, value: { "\($0)" }),
      words: words())
    let read = average.descriptor.makeChartDescriptor().series[1].dataPoints
    // On the bars' axis the line takes the chart's words; past its values it has none.
    #expect(read.count == hours.count)
    #expect(read[1].label == nil && read[5].yValue == nil)
  }
}

/// The third set's gaps on screen, read back pixel by pixel under Keel's default design.
@MainActor @Suite struct LastChartsDrawn {
  func pixel(_ snapshot: Snapshot, _ x: Double, _ y: Double) -> [UInt8]? {
    snapshot.pixel(
      x: Int(Double(snapshot.pixelsWide) * x), y: Int(Double(snapshot.pixelsHigh) * y))
  }

  func near(_ pixel: [UInt8]?, _ color: DesignColor, tolerance: Int = 3) -> Bool {
    let expected = [color.red, color.green, color.blue, UInt8((color.alpha * 255).rounded())]
    guard let pixel, pixel.count == 4 else { return false }
    return zip(pixel, expected).allSatisfy { abs(Int($0) - Int($1)) <= tolerance }
  }

  @Test func aGroupedGapIsAnEmptySlotTheChartsHeight() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    let chart = KeelGroupedBarChart(
      buckets: [.init(label: "", values: [5, nil])],
      series: [.init(name: "A", hue: .sky), .init(name: "B", hue: .violet)], words: words()
    )
    .frame(width: 120, height: 60).keelDesign()
    let snapshot = try OffscreenRenderer.render(chart, appearance: .light)
    #expect(near(pixel(snapshot, 0.3, 0.9), tokens.data.hue(.sky)))
    #expect(pixel(snapshot, 0.3, 0.1)?.last == 0)
    #expect(near(pixel(snapshot, 0.7, 0.1), tokens.data.missing))
    #expect(near(pixel(snapshot, 0.7, 0.9), tokens.data.missing))
  }

  @Test func aCountIsFilledAZeroIsARingAndAGapIsTheMissingFill() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    let chart = KeelCountCircles(
      buckets: [
        .init(label: "", value: 2), .init(label: "", value: 0), .init(label: "", value: nil),
      ],
      hue: .amber, count: { _ in "" }, words: words()
    )
    .frame(width: 120).keelDesign()
    let snapshot = try OffscreenRenderer.render(chart, appearance: .light)
    // Inside each circle, a little off its centre: the hue, nothing, the missing fill. The
    // columns are 36 points wide, 6 apart, so the circles' centres sit at 18, 60 and 102.
    let middle = 0.3
    #expect(near(pixel(snapshot, 0.12, middle), tokens.data.hue(.amber)))
    #expect(pixel(snapshot, 0.47, middle)?.last == 0)
    #expect(near(pixel(snapshot, 0.82, middle), tokens.data.missing))
  }

  @Test func aBarWithALineKeepsItsGapAndTakesThePaleStep() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    let chart = KeelBarLineChart(
      buckets: [.init(label: "", value: 5), .init(label: "", value: nil)], barName: "", hue: .teal,
      line: .init(name: "", values: [], hue: .teal, value: { "\($0)" }), words: words()
    )
    .frame(width: 60, height: 60).keelDesign()
    let snapshot = try OffscreenRenderer.render(chart, appearance: .light)
    #expect(near(pixel(snapshot, 0.25, 0.9), tokens.data.heat(.teal)[RampStep.paused]))
    #expect(near(pixel(snapshot, 0.75, 0.1), tokens.data.missing))
  }
}
