import KeelDesignConfig

// The plain values every chart takes. A chart draws what it is given and computes nothing a person
// reads: the app's engine computes each value, average and trend, and the app writes every word.

/// One bucket of a chart's series: a day, a week or a month, in the order the app gives.
public struct KeelChartBucket: Sendable, Hashable {
  /// The words under the bucket on the chart's axis; empty draws none there.
  public var label: String
  /// The bucket's value, or nil when nothing was entered: drawn as a gap, never as a zero.
  public var value: Double?
  /// Whether the bucket's period is still running, so its value is "so far": drawn lighter.
  public var isOpen: Bool
  /// Whether the chart points at this bucket, such as today: outlined, its label in ink.
  public var isMarked: Bool
  /// The bucket's name for VoiceOver, unique within the chart; nil reads `label`.
  public var spokenLabel: String?

  /// A bucket with its axis words and its value, nil for a gap.
  public init(
    label: String, value: Double?, isOpen: Bool = false, isMarked: Bool = false,
    spokenLabel: String? = nil
  ) {
    self.label = label
    self.value = value
    self.isOpen = isOpen
    self.isMarked = isMarked
    self.spokenLabel = spokenLabel
  }

  /// The bucket's name for VoiceOver.
  var spoken: String { spokenLabel ?? label }
}

/// A goal drawn on a chart.
public enum KeelChartGoal: Sendable, Hashable {
  /// A value to reach: a dashed line, and a bucket at or above it is drawn in the full hue.
  case atLeast(Double)
  /// A limit to stay at or under: a dashed line, and every bucket keeps the full hue.
  case atMost(Double)
  /// A range to stay within: a band in the hue's lightest step.
  case band(ClosedRange<Double>)

  /// The values the goal draws a line at.
  var lines: [Double] {
    switch self {
    case .atLeast(let value), .atMost(let value): [value]
    case .band(let range): [range.lowerBound, range.upperBound]
    }
  }

  /// The highest value the goal reaches.
  var top: Double { lines.max() ?? 0 }
}

/// A labelled value on a chart's value axis: a grid line with the app's words beside it.
public struct KeelChartTick: Sendable, Hashable {
  /// Where the line sits on the value axis.
  public var value: Double
  /// The words beside it.
  public var label: String

  /// A tick at `value` read as `label`.
  public init(value: Double, label: String) {
    self.value = value
    self.label = label
  }
}

/// The words a chart is read with. Every word is the app's: Keel holds none.
public struct KeelChartWords: Sendable {
  /// The chart's name, VoiceOver's title for it.
  public var title: String
  /// The one sentence that says what the chart shows, computed by the app; VoiceOver reads it as
  /// the chart's summary.
  public var summary: String
  /// The name of the axis the buckets run along: "Day".
  public var categoryAxis: String
  /// The name of the value axis, with its unit: "Millilitres".
  public var valueAxis: String
  /// What VoiceOver says for a bucket with no entry.
  public var noEntry: String
  /// What VoiceOver says for an open bucket, whose value is so far.
  public var soFar: String
  /// How VoiceOver says a value.
  public var value: @Sendable (Double) -> String

  /// The words of a chart.
  public init(
    title: String, summary: String, categoryAxis: String, valueAxis: String, noEntry: String,
    soFar: String, value: @escaping @Sendable (Double) -> String
  ) {
    self.title = title
    self.summary = summary
    self.categoryAxis = categoryAxis
    self.valueAxis = valueAxis
    self.noEntry = noEntry
    self.soFar = soFar
    self.value = value
  }
}
