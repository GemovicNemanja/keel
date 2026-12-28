import Foundation
import KeelDesign
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelCharts

/// Every chart in every state drawn offscreen in light and dark. `make snapshots` sets
/// `KEEL_SNAPSHOTS` to a new folder under the temporary directory and the images land there with a
/// `charts-index.json`, for review beside the canvas; they are evidence, never golden images. Without it
/// the sheets are drawn and checked, and nothing is written.
@MainActor @Suite struct ChartSnapshots {
  static let sheets: [(name: String, view: AnyView)] = [
    ("charts-goal-track-and-ring", AnyView(ProgressSheet())),
    ("charts-bars", AnyView(BarSheet())),
    ("charts-lines", AnyView(LineSheet())),
    ("charts-calendar-grids", AnyView(CalendarSheet())),
    ("charts-metric-tiles", AnyView(TileSheet())),
    ("charts-legend", AnyView(LegendSheet())),
    ("charts-stacked-bars", AnyView(StackedSheet())),
    ("charts-ranges", AnyView(RangeSheet())),
    ("charts-week-strips", AnyView(WeekSheet())),
    ("charts-streaks", AnyView(StreakSheet())),
    ("charts-bar-rows", AnyView(RowsSheet())),
    ("charts-grouped-bars", AnyView(GroupedSheet())),
    ("charts-counts-and-meter", AnyView(CountSheet())),
    ("charts-dot-rows", AnyView(DotRowsSheet())),
    ("charts-bars-with-line", AnyView(BarLineSheet())),
    ("charts-states-in-every-hue", AnyView(ColourSheet())),
  ]

  @Test func everySheetIsDrawnInLightAndDarkWithNoWindow() throws {
    let folder = ProcessInfo.processInfo.environment["KEEL_SNAPSHOTS"].map {
      URL(fileURLWithPath: $0, isDirectory: true)
    }
    let windows = OffscreenRenderer.windowCount()
    var index: [[String: String]] = []
    for sheet in Self.sheets {
      for appearance in SnapshotAppearance.allCases {
        let snapshot = try OffscreenRenderer.render(sheet.view.keelDesign(), appearance: appearance)
        #expect(snapshot.distinctColors > 3, "\(sheet.name) in \(appearance) draws")
        let file = "\(sheet.name)-\(appearance.rawValue).png"
        if let folder { try snapshot.png.write(to: folder.appendingPathComponent(file)) }
        index.append(["sheet": sheet.name, "appearance": appearance.rawValue, "file": file])
      }
    }
    #expect(OffscreenRenderer.windowCount() == windows)
    if let folder {
      // Its own index, beside the design sheets' `index.json`, which that suite writes whole.
      let json = try JSONSerialization.data(
        withJSONObject: index, options: [.prettyPrinted, .sortedKeys])
      try json.write(to: folder.appendingPathComponent("charts-index.json"))
    }
  }
}
