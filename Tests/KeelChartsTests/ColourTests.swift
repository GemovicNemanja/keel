import Foundation
import KeelDesign
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelCharts

/// Colours that carry a state, read back pixel by pixel in every hue and every appearance, light,
/// dark and both with Increase Contrast: an open bucket never takes another series' colour, and
/// going over a limit shows by shape even where the warning tone is the hue itself.
@MainActor @Suite struct ChartColours {
  /// A drawn view's pixels, addressed in points.
  struct Drawn {
    let snapshot: Snapshot
    let scale: Double

    @MainActor init<Content: View>(
      _ view: Content, width: CGFloat, appearance: DesignAppearance
    ) throws {
      let base: SnapshotAppearance =
        appearance == .light || appearance == .lightContrast ? .light : .dark
      snapshot = try OffscreenRenderer.render(view, appearance: base)
      scale = Double(snapshot.pixelsWide) / Double(width)
    }

    /// The colour at `x`, `y` in points, red, green and blue from 0 to 1, laid on the opaque
    /// surface every view here draws on.
    func at(_ x: Double, _ y: Double) -> [Double]? {
      guard let pixel = snapshot.pixel(x: Int(x * scale), y: Int(y * scale)), pixel.count == 4
      else { return nil }
      return pixel.prefix(3).map { Double($0) / 255 }
    }
  }

  /// Whether two colours are the same within a few levels of rounding a channel.
  func same(_ first: [Double]?, _ second: [Double], within: Double = 4.0 / 255) -> Bool {
    guard let first else { return false }
    return zip(first, second).allSatisfy { abs($0 - $1) <= within }
  }

  /// Keel's default design, and one whose warning tone is `hue` itself in every appearance: the
  /// worst case for a limit passed in that hue.
  func designs(warnAs hue: DataHue) throws -> [(String, ResolvedDesign)] {
    let light = KeelDesign.resolved.tokens(.light).data.hue(hue)
    let dark = KeelDesign.resolved.tokens(.dark).data.hue(hue)
    func hex(_ color: DesignColor) -> String {
      String(format: "#%02x%02x%02x", color.red, color.green, color.blue)
    }
    let groups =
      #"{"formatVersion": 1, "color": {"warn": {"light": ""# + hex(light)
      + #"", "dark": ""# + hex(dark) + #""}}}"#
    let override = DesignResolver.resolve(try DesignConfiguration(data: Data(groups.utf8)))
    #expect(override.diagnostics.isEmpty)
    #expect(override.design.tokens(.dark).color.warn == dark)
    return [("default", DesignResolver.resolve(nil).design), ("warn as \(hue)", override.design)]
  }

  // MARK: Grouped bars

  @Test func anOpenGroupedBarKeepsItsSeriesColourUnderAHatchInEveryHue() throws {
    for hue in DataHue.allCases {
      for appearance in DesignAppearance.allCases {
        let tokens = KeelDesign.resolved.tokens(appearance)
        let ground = tokens.color.surface.over(nil)
        // The canvas's palette for kinds of one subject: the full hue, then a lighter step.
        let series: [KeelChartCategory] = [
          .init(name: "First", hue: hue), .init(name: "Second", hue: hue, step: 2),
        ]
        let chart = KeelGroupedBarChart(
          buckets: [
            .init(label: "", values: [5, 5]), .init(label: "", values: [5, 5], isOpen: true),
          ], series: series, words: words()
        )
        .frame(width: 120, height: 80)
        .background(Color(tokens.color.surface))
        .environment(\.keelTokens, tokens)
        let drawn = try Drawn(chart, width: 120, appearance: appearance)
        let first = tokens.data.hue(hue).over(ground)
        let second = tokens.data.heat(hue)[2].over(ground)
        let hatch = tokens.hatchInk(over: tokens.data.hue(hue)).over(ground)
        // Two slots of 60 points: each holds its first series' bar from 8 to 28 points in, and
        // its second's from 32 to 52; a bar of 5 rises from the foot to 13 percent of the height.
        func share(_ left: Double, _ colour: [Double]) -> Double {
          var hits = 0
          var all = 0
          for x in stride(from: left + 3, to: left + 17, by: 0.5) {
            for y in stride(from: 30.0, to: 76, by: 0.5) {
              all += 1
              if same(drawn.at(x, y), colour) { hits += 1 }
            }
          }
          return Double(hits) / Double(max(all, 1))
        }
        let label = "\(hue) in \(appearance)"
        #expect(share(8, first) > 0.95, "a closed bar is its series' colour, \(label)")
        #expect(share(68, first) > 0.3, "an open bar keeps its series' colour, \(label)")
        #expect(share(68, hatch) > 0.1, "an open bar is hatched, \(label)")
        #expect(share(68, second) < 0.25, "an open bar is not the second series, \(label)")
        #expect(share(92, second) > 0.3, "the open second series keeps its step, \(label)")
      }
    }
  }

  @Test func theHatchStandsOutOnEveryStepOfEveryHue() {
    for appearance in DesignAppearance.allCases {
      let tokens = KeelDesign.resolved.tokens(appearance)
      let ground = tokens.color.surface.over(nil)
      for hue in DataHue.allCases {
        for step in tokens.data.heat(hue) + [tokens.data.hue(hue)] {
          let back = step.over(ground)
          let ratio = contrastRatio(tokens.hatchInk(over: step).over(back), back)
          #expect(ratio >= 3, "\(hue) at \(step.alpha) in \(appearance): \(ratio)")
        }
      }
    }
  }

  // MARK: A limit passed

  @Test func goingOverALimitShowsByShapeOnTheTrackInEveryHue() throws {
    for hue in DataHue.allCases {
      for (name, design) in try designs(warnAs: hue) {
        for appearance in DesignAppearance.allCases {
          let tokens = design.tokens(appearance)
          let ground = tokens.color.surface.over(nil)
          func bar(_ value: Double) throws -> Drawn {
            let view = KeelGoalBar(
              value: value, goal: 4, kind: .atMost, hue: hue, title: "Today", summary: ""
            )
            .frame(width: 200)
            .background(Color(tokens.color.surface))
            .environment(\.keelTokens, tokens)
            return try Drawn(view, width: 200, appearance: appearance)
          }
          let atLimit = try bar(4)
          let over = try bar(5)
          let middle = Double(over.snapshot.pixelsHigh) / over.scale / 2
          let fill = tokens.data.hue(hue).over(ground)
          let warn = tokens.color.warn.over(ground)
          let track = tokens.data.empty.over(ground)
          let label = "\(hue), \(name), \(appearance)"
          // Five of four: the limit at 160 of 200 points, a cut 6 points wide around its tick.
          #expect(same(atLimit.at(157.5, middle), fill), "at the limit the track is full, \(label)")
          #expect(same(over.at(157.5, middle), track), "over, the track breaks, \(label)")
          #expect(same(over.at(160, middle), tokens.data.goal.over(ground)), "tick, \(label)")
          #expect(same(over.at(120, middle), fill), "the hue up to the limit, \(label)")
          #expect(same(over.at(185, middle), warn), "the warning tone past it, \(label)")
          // The cut shows the track, which both fills stand clear of.
          #expect(contrastRatio(fill, track) >= 3, "the hue against the track, \(label)")
          #expect(contrastRatio(warn, track) >= 3, "the warning tone against the track, \(label)")
        }
      }
    }
  }

  @Test func goingOverALimitShowsByShapeOnTheRingInEveryHue() throws {
    for hue in DataHue.allCases {
      for (name, design) in try designs(warnAs: hue) {
        for appearance in DesignAppearance.allCases {
          let tokens = design.tokens(appearance)
          let ground = tokens.color.surface.over(nil)
          func ring(_ value: Double) throws -> Drawn {
            let view = KeelGoalRing(
              value: value, goal: 4, kind: .atMost, hue: hue, diameter: 76, valueText: "",
              caption: "", title: "This week", summary: ""
            )
            .background(Color(tokens.color.surface))
            .environment(\.keelTokens, tokens)
            return try Drawn(view, width: 76, appearance: appearance)
          }
          let atLimit = try ring(4)
          let over = try ring(5)
          // The arc's middle line: 38 points from the edge less its inset of 2 and half its 6.
          let radius = 38.0 - 2 - 3
          let round = 2 * Double.pi * radius
          func point(_ fraction: Double) -> (Double, Double) {
            let angle = (fraction * 360 - 90) * .pi / 180
            return (38 + radius * cos(angle), 38 + radius * sin(angle))
          }
          func colour(_ drawn: Drawn, _ fraction: Double) -> [Double]? {
            let (x, y) = point(fraction)
            return drawn.at(x, y)
          }
          let fill = tokens.data.hue(hue).over(ground)
          let warn = tokens.color.warn.over(ground)
          let track = tokens.data.empty.over(ground)
          let label = "\(hue), \(name), \(appearance)"
          // Five of four: the limit at 0.8 of the way round; 2 points past it is inside the cut,
          // and so is the middle of the cut before the top.
          let beside = 0.8 + 2 / round
          let top = 1 - (6 + 6) / round / 2
          #expect(same(colour(atLimit, beside), fill), "at the limit the ring is full, \(label)")
          #expect(same(colour(over, beside), track), "over, the ring breaks, \(label)")
          #expect(same(colour(atLimit, top), fill), "at the limit, full to the top, \(label)")
          #expect(same(colour(over, top), track), "over, cut before the top, \(label)")
          #expect(same(colour(over, 0.4), fill), "the hue up to the limit, \(label)")
          #expect(same(colour(over, 0.9), warn), "the warning tone past it, \(label)")
        }
      }
    }
  }
}
