import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One row of dot rows: a bucket's label, its value on the shared axis and the app's words for it.
public struct KeelDotRow: Sendable, Hashable {
  /// The words before the track: "Thu".
  public var label: String
  /// Where the dot sits on the axis, such as minutes after midnight; nil draws no dot.
  public var value: Double?
  /// The app's words after the track: "15:20", "no entry", "10:30 so far".
  public var words: String
  /// Whether the row's period is still running, so its value is so far.
  public var isOpen: Bool
  /// Whether the chart points at this row, such as today: its dot ringed, its label in ink.
  public var isMarked: Bool
  /// The row's name for VoiceOver; nil reads `label`.
  public var spokenLabel: String?

  /// A row labelled `label` with its dot at `value`, or none, and the app's `words` after it.
  public init(
    label: String, value: Double?, words: String, isOpen: Bool = false, isMarked: Bool = false,
    spokenLabel: String? = nil
  ) {
    self.label = label
    self.value = value
    self.words = words
    self.isOpen = isOpen
    self.isMarked = isMarked
    self.spokenLabel = spokenLabel
  }

  /// The row as a bucket, for VoiceOver.
  var bucket: KeelChartBucket {
    KeelChartBucket(label: label, value: value, isOpen: isOpen, spokenLabel: spokenLabel)
  }
}

/// A row a bucket, each one value as a dot on a shared axis, such as the time of the day's last
/// entry: the label before a `space.12` track on the inset fill, a hairline in `data.grid` at each
/// of the app's ticks inside the axis, a `space.8` dot in the hue, and the app's words after it. A
/// row with no value has no dot, and its words are muted; the marked row's dot is ringed in the
/// surface colour and ink, its label in ink. The app's ticks sit under the tracks. VoiceOver reads
/// the app's title and summary, and Audio Graphs the values.
public struct KeelDotRows: View {
  let rows: [KeelDotRow]
  let domain: ClosedRange<Double>
  let ticks: [KeelChartTick]
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A row for each of `rows` with its dot in `hue` on an axis spanning `domain`, and the app's
  /// `ticks` as grid lines and words under the rows.
  public init(
    rows: [KeelDotRow], domain: ClosedRange<Double>, ticks: [KeelChartTick] = [], hue: DataHue,
    words: KeelChartWords
  ) {
    self.rows = rows
    self.domain = domain
    self.ticks = ticks
    self.hue = hue
    self.words = words
  }

  var span: Double { max(domain.upperBound - domain.lowerBound, .ulpOfOne) }

  /// The ticks strictly inside the axis, which draw a grid line on each track.
  var innerTicks: [KeelChartTick] {
    ticks.filter { $0.value > domain.lowerBound && $0.value < domain.upperBound }
  }

  /// The rows, the labels and the words each in a column as wide as its widest, and the ticks
  /// under the tracks.
  public var body: some View {
    Grid(alignment: .leading, horizontalSpacing: tokens.space.s8, verticalSpacing: tokens.space.s6)
    {
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        GridRow {
          Text(verbatim: row.label)
            .keelType(.section, weight: row.isMarked ? .medium : .regular)
            .foregroundStyle(Color(row.isMarked ? tokens.color.ink : tokens.color.muted))
            .fixedSize()
          track(row)
            .frame(maxWidth: .infinity)
            .frame(height: tokens.space.s12)
          Text(verbatim: row.words)
            .keelType(.section)
            .monospacedDigit()
            .foregroundStyle(Color(row.value == nil ? tokens.color.muted : tokens.color.body))
            .fixedSize()
            .gridColumnAlignment(.trailing)
        }
      }
      if !ticks.isEmpty {
        GridRow {
          Color.clear.frame(width: 0, height: 0).gridCellUnsizedAxes([.horizontal, .vertical])
          AxisLabels(
            labels: ticks.map {
              AxisLabel(at: ($0.value - domain.lowerBound) / span, text: $0.label, marked: false)
            })
          Color.clear.frame(width: 0, height: 0).gridCellUnsizedAxes([.horizontal, .vertical])
        }
      }
    }
    .keelAnimates(.state, value: rows)
    .chartAccessibility(descriptor)
  }

  var descriptor: ChartDescriptor {
    ChartDescriptor(
      words: words, buckets: rows.map(\.bucket), goal: nil, range: domain, continuous: false)
  }

  func track(_ row: KeelDotRow) -> some View {
    Chart {
      ForEach(innerTicks, id: \.self) { tick in
        RuleMark(x: .value("Tick", tick.value))
          .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline))
          .foregroundStyle(Color(tokens.data.grid))
      }
      if let value = row.value {
        PointMark(x: .value("Value", value), y: .value("Middle", 0.0))
          .symbolSize(tokens.space.s8 * tokens.space.s8)
          .foregroundStyle(tokens.hue(hue))
      }
    }
    .chartXScale(domain: domain)
    .chartYScale(domain: -1.0...1.0)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartPlotStyle { plot in
      plot.background(Capsule().fill(Color(tokens.color.inset)))
    }
    .chartOverlay { proxy in ring(row, proxy: proxy) }
  }

  /// The marked dot's ring: a hairline of the surface colour, then one of ink.
  func ring(_ row: KeelDotRow, proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      if row.isMarked, let value = row.value, let x = proxy.position(forX: value) {
        let inner = tokens.space.s8 + 2 * ChartStroke.hairline
        let outer = inner + 2 * ChartStroke.hairline
        ZStack {
          Circle().strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.hairline)
            .frame(width: outer, height: outer)
          Circle().strokeBorder(Color(tokens.color.surface), lineWidth: ChartStroke.hairline)
            .frame(width: inner, height: inner)
        }
        .position(x: frame.minX + x, y: frame.midY)
      }
    }
  }
}
