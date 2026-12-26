import Accessibility
import SwiftUI

/// What VoiceOver and Audio Graphs read for a chart: the app's title and summary sentence, its
/// buckets in order, a gap as a point with no value and the app's word for it, an open bucket with
/// the app's word for "so far", and the goal's lines as the value axis's grid lines.
struct ChartDescriptor: AXChartDescriptorRepresentable {
  let words: KeelChartWords
  let buckets: [KeelChartBucket]
  let goal: KeelChartGoal?
  let range: ClosedRange<Double>
  /// Whether the buckets are points along a line rather than separate bars.
  let continuous: Bool
  /// The app's words for each bucket in place of the gap and "so far" words, when it gives
  /// them: a calendar day's state.
  var pointLabels: [String]? = nil

  func makeChartDescriptor() -> AXChartDescriptor {
    let points = buckets.enumerated().map { index, bucket -> AXDataPoint in
      let label: String? =
        pointLabels.flatMap { index < $0.count ? $0[index] : nil }
        ?? (bucket.value == nil ? words.noEntry : bucket.isOpen ? words.soFar : nil)
      return AXDataPoint(x: bucket.spoken, y: bucket.value, label: label)
    }
    let category = AXCategoricalDataAxisDescriptor(
      title: words.categoryAxis, categoryOrder: buckets.map(\.spoken))
    let value = AXNumericDataAxisDescriptor(
      title: words.valueAxis, range: range, gridlinePositions: goal?.lines ?? [],
      valueDescriptionProvider: words.value)
    let series = AXDataSeriesDescriptor(
      name: words.title, isContinuous: continuous, dataPoints: points)
    return AXChartDescriptor(
      title: words.title, summary: words.summary, xAxis: category, yAxis: value, series: [series])
  }
}

extension View {
  /// Makes the chart one element VoiceOver reads by its title and summary sentence, with its data
  /// for Audio Graphs.
  func chartAccessibility(_ descriptor: ChartDescriptor) -> some View {
    accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: descriptor.words.title))
      .accessibilityValue(Text(verbatim: descriptor.words.summary))
      .accessibilityChartDescriptor(descriptor)
  }

  /// Makes a figure with no series one element VoiceOver reads by its title and summary sentence.
  func figureAccessibility(title: String, summary: String) -> some View {
    accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: title))
      .accessibilityValue(Text(verbatim: summary))
  }
}
