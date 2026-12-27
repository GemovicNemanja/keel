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
    chartAccessibility(descriptor, words: descriptor.words)
  }

  /// Makes the chart one element VoiceOver reads by its title and summary sentence, with its
  /// series for Audio Graphs.
  func chartAccessibility(_ descriptor: SeriesDescriptor) -> some View {
    chartAccessibility(descriptor, words: descriptor.words)
  }

  func chartAccessibility(
    _ descriptor: some AXChartDescriptorRepresentable, words: KeelChartWords
  ) -> some View {
    accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: words.title))
      .accessibilityValue(Text(verbatim: words.summary))
      .accessibilityChartDescriptor(descriptor)
  }

  /// Makes a figure with no series one element VoiceOver reads by its title and summary sentence.
  func figureAccessibility(title: String, summary: String) -> some View {
    accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: title))
      .accessibilityValue(Text(verbatim: summary))
  }
}

/// What VoiceOver and Audio Graphs read for a chart of several series over the same buckets: the
/// app's title and summary, one series each, a bucket with no entry as points with no value.
struct SeriesDescriptor: AXChartDescriptorRepresentable {
  /// One series: its name and a value or nil a bucket, with a second value a bucket for a range,
  /// and its own words a bucket in place of the chart's, such as for a value on an axis of its own.
  struct Series {
    let name: String
    let values: [Double?]
    var ends: [Double?]? = nil
    var labels: [String?]? = nil
  }

  let words: KeelChartWords
  let categories: [String]
  let series: [Series]
  /// The app's word for each bucket, such as for no entry or so far; nil says nothing more.
  let labels: [String?]
  let range: ClosedRange<Double>
  let gridlines: [Double]

  func makeChartDescriptor() -> AXChartDescriptor {
    let category = AXCategoricalDataAxisDescriptor(
      title: words.categoryAxis, categoryOrder: categories)
    let value = AXNumericDataAxisDescriptor(
      title: words.valueAxis, range: range, gridlinePositions: gridlines,
      valueDescriptionProvider: words.value)
    let described = series.map { one in
      let points = categories.enumerated().map { index, name -> AXDataPoint in
        let y = index < one.values.count ? one.values[index] : nil
        let end = one.ends.flatMap { index < $0.count ? $0[index] : nil }
        return AXDataPoint(
          x: name, y: y, additionalValues: end.map { [.number($0)] } ?? [],
          label: one.labels.flatMap { index < $0.count ? $0[index] : nil }
            ?? (index < labels.count ? labels[index] : nil))
      }
      return AXDataSeriesDescriptor(name: one.name, isContinuous: false, dataPoints: points)
    }
    return AXChartDescriptor(
      title: words.title, summary: words.summary, xAxis: category, yAxis: value,
      series: described)
  }
}
