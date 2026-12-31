import KeelDesign
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelCharts

/// What the charts put on screen, read back pixel by pixel under Keel's default design.
@MainActor @Suite struct ChartsDrawn {
  /// The pixel at fractions `x` and `y` of the image, as bytes.
  func pixel(_ snapshot: Snapshot, _ x: Double, _ y: Double) -> [UInt8]? {
    snapshot.pixel(
      x: Int(Double(snapshot.pixelsWide) * x), y: Int(Double(snapshot.pixelsHigh) * y))
  }

  func near(_ pixel: [UInt8]?, _ color: DesignColor, tolerance: Int = 3) -> Bool {
    let expected = [color.red, color.green, color.blue, UInt8((color.alpha * 255).rounded())]
    guard let pixel, pixel.count == 4 else { return false }
    return zip(pixel, expected).allSatisfy { abs(Int($0) - Int($1)) <= tolerance }
  }

  @Test func aGapIsAnEmptySlotAndAnOpenBucketIsLighter() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    let chart = KeelBarChart(
      buckets: [
        .init(label: "", value: 5), .init(label: "", value: nil),
        .init(label: "", value: 5, isOpen: true),
      ], hue: .sky, words: words()
    )
    .frame(width: 90, height: 60)
    .keelDesign()
    let snapshot = try OffscreenRenderer.render(chart, appearance: .light)
    // Near the foot of each slot: the full hue, the missing fill, the lighter step.
    #expect(near(pixel(snapshot, 1.0 / 6, 0.9), tokens.data.hue(.sky)))
    #expect(near(pixel(snapshot, 3.0 / 6, 0.9), tokens.data.missing))
    #expect(near(pixel(snapshot, 5.0 / 6, 0.9), tokens.data.heat(.sky)[RampStep.under]))
    // The gap stands the chart's full height, where no bar of 5 reaches.
    #expect(near(pixel(snapshot, 3.0 / 6, 0.1), tokens.data.missing))
    #expect(pixel(snapshot, 1.0 / 6, 0.1)?.last == 0)
  }

  @Test func aLimitPassedFillsOnPastItInTheWarningTone() throws {
    let tokens = KeelDesign.resolved.tokens(.light)
    func at(_ x: Double, _ value: Double) throws -> [UInt8]? {
      let bar = KeelGoalBar(
        value: value, goal: 10, kind: .atMost, hue: .fuchsia, title: "Today", summary: ""
      )
      .frame(width: 100).keelDesign()
      return pixel(try OffscreenRenderer.render(bar, appearance: .light), x, 0.5)
    }
    #expect(near(try at(0.5, 6), tokens.data.hue(.fuchsia)))
    // Twelve of ten: the hue up to the limit at five sixths of the track, the warning tone past it.
    #expect(near(try at(0.5, 12), tokens.data.hue(.fuchsia)))
    #expect(near(try at(0.95, 12), tokens.color.warn))
  }
}
