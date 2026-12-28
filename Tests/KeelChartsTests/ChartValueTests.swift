import Accessibility
import Foundation
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelCharts

@Suite struct GapsAndOpenPeriods {
  @Test func aMissingBucketIsAGapAndAZeroIsAStub() {
    #expect(BarShape(.init(label: "", value: nil), goal: nil) == .gap)
    #expect(BarShape(.init(label: "", value: 0), goal: nil) == .zero)
    #expect(BarShape(.init(label: "", value: nil), goal: .atLeast(10)) == .gap)
  }

  @Test func anOpenBucketIsLighterAndAnAtMostGoalJudgesNothing() {
    #expect(BarShape(.init(label: "", value: 5, isOpen: true), goal: nil) == .bar(5, light: true))
    #expect(BarShape(.init(label: "", value: 5), goal: .atLeast(10)) == .bar(5, light: true))
    #expect(BarShape(.init(label: "", value: 12), goal: .atLeast(10)) == .bar(12, light: false))
    #expect(BarShape(.init(label: "", value: 12), goal: .atMost(10)) == .bar(12, light: false))
    #expect(BarShape(.init(label: "", value: 4), goal: .atMost(10)) == .bar(4, light: false))
  }

  @Test func theBarAxisStartsAtZeroAndHoldsTheGoal() {
    #expect(barTop([nil, nil], goal: nil) == 1)
    #expect(barTop([1, nil, 4], goal: nil) > 4)
    #expect(barTop([1, nil, 4], goal: .atLeast(10)) > 10)
    #expect(barTop([1, 4], goal: .band(2...6)) > 6)
  }

  @Test func aLineBreaksAtEveryGapAndNeverPassesThroughZero() {
    let found = runs([1, 2, nil, nil, 3, nil, 4, 5])
    #expect(found.map { $0.map(\.index) } == [[0, 1], [4], [6, 7]])
    #expect(found.flatMap { $0 }.allSatisfy { $0.value != 0 })
    #expect(runs([nil, nil]).isEmpty)
    #expect(runs([]).isEmpty)
  }

  @Test func theLineAxisHoldsTheValuesTheTrendTheGoalAndTheTicks() {
    let domain = lineDomain(
      [80, nil, 82], trend: [81, nil, 81.5], goal: .atLeast(78),
      ticks: [KeelChartTick(value: 84, label: "84")])
    #expect(domain.lowerBound < 78 && domain.upperBound > 84)
    #expect(lineDomain([nil], trend: nil, goal: nil, ticks: []) == 0...1)
  }

  @Test func aGoalsFillAndPaceAreFractionsOfItsTrack() {
    let half = GoalProgress(value: 1_250, goal: 2_500, pace: 1_500, kind: .atLeast)
    #expect(half.fill == 0.5 && half.pace == 0.6 && !half.over)
    let past = GoalProgress(value: 3_000, goal: 2_500, pace: nil, kind: .atLeast)
    #expect(past.fill == 1 && past.pace == nil && !past.over)
    let under = GoalProgress(value: 158, goal: 400, pace: nil, kind: .atMost)
    #expect(under.fill == 158.0 / 400 && !under.over)
    let over = GoalProgress(value: 2_450, goal: 2_300, pace: nil, kind: .atMost)
    #expect(over.fill == 1 && over.over && over.limit == 2_300.0 / 2_450)
    #expect(under.limit == nil && past.limit == nil)
    // Past a limit the track spans the value: the pace shrinks with the limit.
    let paced = GoalProgress(value: 5, goal: 4, pace: 2, kind: .atMost)
    #expect(paced.limit == 0.8 && paced.pace == 0.5 * 0.8)
    #expect(GoalProgress(value: 5, goal: 0, pace: nil, kind: .atMost).limit == 0)
    // The part past the limit keeps its least length and the cut its width, however far over.
    #expect(paced.limitAt(length: 200, least: 12, cut: 6) == 160)
    #expect(over.limitAt(length: 200, least: 12, cut: 6) == 185)
    #expect(under.limitAt(length: 200, least: 12, cut: 6) == nil)
    #expect(GoalProgress(value: 5, goal: 0, pace: 1, kind: .atLeast).fill == 0)
    #expect(GoalProgress(value: -5, goal: 10, pace: nil, kind: .atLeast).fill == 0)
  }
}

@MainActor @Suite struct SummarySentence {
  @Test func theBarChartPassesTheSummaryAndItsGapsAndOpenBucketToVoiceOver() throws {
    let summary = "1,250 of 2,000 so far today. Goal met on 4 of the last 6 days."
    let chart = KeelBarChart(
      buckets: week, goal: .atLeast(2_000), hue: .sky, words: words(summary))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == summary)
    #expect(descriptor.title == "Intake a day")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points.count == week.count)
    // The gap has no value and is said as the app's word for it, never as zero.
    #expect(points[2].yValue == nil)
    #expect(points[2].label == "No entry")
    // The logged zero is a value.
    #expect(points[4].yValue?.__number == 0)
    #expect(points[4].label == nil)
    // Today is so far.
    #expect(points[6].yValue?.__number == 1_250)
    #expect(points[6].label == "So far")
    let axis = try #require(descriptor.xAxis as? AXCategoricalDataAxisDescriptor)
    #expect(axis.categoryOrder == week.map { $0.spokenLabel ?? $0.label })
    #expect(descriptor.yAxis?.gridlinePositions == [2_000])
    #expect(descriptor.yAxis?.range.lowerBound == 0)
    #expect(descriptor.yAxis?.valueDescriptionProvider(2_000) == "2000 mL")
  }

  @Test func theLineChartPassesTheSummaryAndItsGaps() throws {
    let summary = "The trend went from 82.5 to 80.2 over 90 days."
    let chart = KeelLineChart(
      points: readings, trend: trend, goal: .band(72...74), hue: .slate, words: words(summary))
    let descriptor = chart.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == summary)
    let series = try #require(descriptor.series.first)
    #expect(series.isContinuous)
    #expect(series.dataPoints[41].yValue == nil && series.dataPoints[41].label == "No entry")
    #expect(descriptor.yAxis?.gridlinePositions == [72, 74])
  }

  @Test func theCalendarGridSaysEachDaysStateAndLeavesOutDaysOutsideIt() throws {
    let cells: [KeelCalendarCell] = [
      .init(state: .outside, spokenLabel: "Sunday 1 February", stateWord: ""),
      .init(state: .done, spokenLabel: "Monday 2 February", stateWord: "Done"),
      .init(state: .skipped, spokenLabel: "Tuesday 3 February", stateWord: "Skipped"),
      .init(state: .notDone, spokenLabel: "Wednesday 4 February", stateWord: "Not done"),
      .init(state: .notDue, spokenLabel: "Thursday 5 February", stateWord: "Not due"),
      .init(state: .level(3), spokenLabel: "Friday 6 February", stateWord: "45 minutes"),
      .init(
        state: .noEntry, isOpen: true, spokenLabel: "Saturday 7 February", stateWord: "Open"),
    ]
    let grid = KeelCalendarGrid(
      columns: [cells], cell: 9, gap: 3, hue: .amber, words: words("Done on 1 of 2 due days."))
    let descriptor = grid.descriptor.makeChartDescriptor()
    #expect(descriptor.summary == "Done on 1 of 2 due days.")
    let points = try #require(descriptor.series.first).dataPoints
    #expect(points.count == 6)
    #expect(
      points.map(\.label) == ["Done", "Skipped", "Not done", "Not due", "45 minutes", "Open"])
    #expect(points.map { $0.yValue?.__number } == [1, nil, 0, nil, 3, nil])
  }
}

@Suite struct ChartSources {
  static func sources() throws -> [(name: String, text: String)] {
    let folder = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/KeelCharts")
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
      .filter { $0.hasSuffix(".swift") }.sorted()
    #expect(!names.isEmpty)
    return try names.map {
      ($0, try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8))
    }
  }

  @Test func everyMotionNamesADesignToken() throws {
    for (name, text) in try Self.sources() {
      for refused in [
        ".animation(", "withAnimation", ".transition(", ".contentTransition(", "Spring(",
      ] {
        #expect(!text.contains(refused), "\(name) uses \(refused); use a keel motion modifier")
      }
    }
  }

  @Test func noColourIsWrittenInTheSources() throws {
    let literals = [
      "Color(red", "Color(.sRGB", "Color(white", "Color.black", "Color.white", "Color.red",
      "Color.blue", "Color.green", "Color.gray", ".opacity(",
    ]
    for (name, text) in try Self.sources() {
      for refused in literals {
        #expect(!text.contains(refused), "\(name) writes \(refused); take it from the tokens")
      }
    }
  }
}
