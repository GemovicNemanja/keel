import AppKit
import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// Words, `length` characters of them.
func prose(_ length: Int) -> String {
  String(
    repeating: "the routine reads every new message and writes one file ", count: length / 56 + 1
  )
  .prefix(length).description
}

/// A window's surfaces holding more than fits and less, laid out with no window: each stops at its
/// bound with its body scrolling once and its footer in view, and is as tall as its content below
/// the bound.
@MainActor @Suite struct LongContent {
  let light = DefaultDesign.resolved.tokens(.light)

  func fitting(_ view: some View) -> CGSize {
    NSHostingView(rootView: view.environment(\.keelTokens, light)).fittingSize
  }

  /// A page of `rows` facts under a title bar, its footer red so the image shows it.
  func page(rows: Int) -> some View {
    KeelWindowPage(escape: {}) {
      KeelTitleBar("Title", leading: { KeelWindowControls() }, trailing: { EmptyView() })
    } content: {
      VStack(alignment: .leading, spacing: 12) {
        ForEach(0..<rows, id: \.self) { KeelFactRow("Fact \($0)", value: "Value") }
      }
    } footer: {
      Color(red: 1, green: 0, blue: 0).frame(height: 40)
    }
    .keelCanvas(width: 560)
  }

  @Test func theCanvasReportsAViewThatCannotFitIt() {
    let long = prose(600)
    #expect(fitting(Text(long).lineLimit(1).fixedSize().keelCanvas(width: 300)).width > 300)
    #expect(fitting(Text(long).keelCanvas(width: 300)).width == 300)
    let token = String(repeating: "segment_", count: 25)
    #expect(
      fitting(Text(token).font(.system(size: 12, design: .monospaced)).keelCanvas(width: 300)).width
        == 300)
  }

  /// At the window's bound, and at a lower screen's, the page stops there and its last points are
  /// its footer; below the bound it is as tall as its content; with no bound it is drawn whole.
  @Test(arguments: [800.0, 480.0])
  func aLongPageStopsAtItsBoundWithItsFooterInView(_ bound: Double) throws {
    let tall = page(rows: 80).environment(\.keelTallest, bound)
    #expect(abs(fitting(tall).height - bound) < 0.5, "\(fitting(tall))")
    let shot = try OffscreenRenderer.render(
      tall.environment(\.keelTokens, light), size: CGSize(width: 560, height: bound),
      appearance: .light)
    let bottom = shot.pixel(x: shot.pixelsWide / 2, y: shot.pixelsHigh - 4)
    #expect(near(bottom, [255, 0, 0, 255]), "the footer is in view: \(String(describing: bottom))")
    let short = fitting(page(rows: 3).environment(\.keelTallest, bound)).height
    #expect(short < bound, "a short page is as tall as its content")
    #expect(fitting(page(rows: 80)).height > 800, "with no bound it is drawn whole")
  }

  /// A question stops at its bound, its buttons in view, and a short one stays small.
  @Test func aLongQuestionStopsAtItsBoundAndAShortOneStaysSmall() {
    func question(_ message: String) -> some View {
      KeelQuestion("Stop them?", message: message, problem: "The last answer failed.") {
        Button("Cancel") {}.buttonStyle(.keel(.quiet))
        Button("Stop") {}.buttonStyle(.keel(.primary))
      }
      .keelCanvas(width: 420)
      .environment(\.keelTallest, 400)
    }
    #expect(fitting(question(prose(6000))).height == 400)
    #expect(fitting(question(prose(80))).height < 300)
  }
}

/// The window parts' measures: lines plus space steps, under the default and a changed design.
@MainActor @Suite struct WindowPartMeasures {
  nonisolated static let scaled = """
    "space": {"2": 3, "4": 5, "6": 7, "8": 9, "12": 9, "16": 21, "20": 22, "24": 26},
    "type": {"size": {"body": 16, "caption": 14, "section": 9}}
    """

  func size(_ view: some View, _ tokens: DesignTokens) -> CGSize {
    NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
  }

  @Test(arguments: [nil, scaled])
  func partsFollowTheLinesAndTheSpaceSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let controls = size(KeelWindowControls(), tokens)
    #expect(abs(controls.width - (3 * space.s12 + 2 * space.s8)) < 0.01)
    #expect(abs(controls.height - space.s12) < 0.01)
    let drawn = size(KeelWindowControls().environment(\.keelDrawsWindowControls, true), tokens)
    #expect(drawn == controls, "drawn or not, the slot is as wide")
    let pager = size(
      KeelPager(
        position: "2 of 5", previousLabel: "Previous", previous: {}, nextLabel: "Next",
        next: nil), tokens)
    #expect(abs(pager.height - tokens.line(.caption)) < 0.01, "a chevron as tall as its line")
    let step = size(KeelNumberedStep("1", text: "Choose a folder"), tokens)
    #expect(abs(step.height - (tokens.line(.body) + space.s4)) < 0.01)
    #expect(abs(size(KeelStepBar(reached: [true, false]), tokens).height - space.s4) < 0.01)
    let note = size(
      KeelFooterNote(prose(400), width: 240).frame(width: 300, alignment: .leading), tokens)
    #expect(note.height > tokens.line(.caption) * 2, "a long note wraps inside its width \(note)")
  }

  /// Every card in the grid is as tall as the tallest at its column's width, two to a row.
  @Test func theCardGridKeepsOneHeightTwoToARow() {
    let tokens = DefaultDesign.resolved.tokens(.light)
    let grid = KeelCardGrid(spacing: 12) {
      Color.clear.frame(height: 30)
      Color.clear.frame(height: 64)
      Color.clear.frame(height: 10)
    }
    .frame(width: 412)
    #expect(abs(size(grid, tokens).height - (64 * 2 + 12)) < 0.01)
    #expect(KeelCardGrid(spacing: 12).column(412) == 200)
  }

  /// The step bar fills the steps reached on the action fill and the rest on the raised one, and
  /// a progress bar fills from its leading edge, held between empty and full.
  @Test func theBarsFillWhatIsReached() throws {
    let tokens = DefaultDesign.resolved.tokens(.light)
    let roles = tokens.color
    func ends(_ view: some View) throws -> (start: [UInt8]?, end: [UInt8]?) {
      let shot = try OffscreenRenderer.render(
        view.environment(\.keelTokens, tokens), size: CGSize(width: 200, height: 4),
        appearance: .light)
      let y = shot.pixelsHigh / 2
      return (
        shot.pixel(x: shot.pixelsWide / 8, y: y), shot.pixel(x: shot.pixelsWide * 7 / 8, y: y)
      )
    }
    let steps = try ends(KeelStepBar(reached: [true, false]))
    #expect(near(steps.start, bytes(roles.action)) && near(steps.end, bytes(roles.raised)))
    let half = try ends(KeelProgressBar(fraction: 0.5))
    #expect(near(half.start, bytes(roles.action)) && near(half.end, bytes(roles.raised)))
    let over = try ends(KeelProgressBar(fraction: 2))
    #expect(near(over.end, bytes(roles.action)), "more than full is full")
  }
}

/// The window parts, as one sheet: the title bar with its drawn controls and a pager, a page
/// heading, a body, a question asked in place and a footer with its note, in a window frame; the
/// stepper, numbered steps and a card grid; and a small question window.
struct WindowPagesSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Window pages") {
      HStack(alignment: .top, spacing: tokens.space.s24) {
        KeelWindowFrame {
          KeelWindowPage(escape: {}) {
            KeelTitleBar("Needs you", leading: { KeelWindowControls() }) {
              KeelPager(
                position: "2 of 5", previousLabel: "Previous", previous: {}, nextLabel: "Next",
                next: nil)
            }
          } content: {
            KeelPageHeading("Approve the change", above: { Text(verbatim: "Asked a minute ago") }) {
              Text(verbatim: "One sentence says what the page shows.")
            }
          } question: {
            KeelNotice("A question asked in place sits here.", tone: .danger, glyph: .warning)
              .padding(tokens.space.s16)
          } footer: {
            KeelFooter {
              KeelFooterNote("What the decision covers, in one sentence.", width: 200)
            } trailing: {
              Button("Not now") {}.buttonStyle(.keel(.secondary))
              Button("Approve") {}.buttonStyle(.keel(.primary))
            }
          }
          .keelCanvas(width: 420)
        }
        VStack(alignment: .leading, spacing: tokens.space.s16) {
          KeelStepBar(reached: [true, true, false, false])
          KeelNumberedStep("1", text: "Choose a folder.")
          KeelNumberedStep("2", text: "Connect your tools.")
          KeelProgressBar(fraction: 0.4)
          KeelCardGrid(spacing: tokens.space.s12) {
            KeelPanel {
              Text(verbatim: "A card").padding(tokens.space.s12)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            KeelPanel {
              Text(verbatim: "A taller card with more words").padding(tokens.space.s12)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
          }
          KeelWindowFrame {
            KeelQuestion("Stop them?", message: "Two runs are still going.") {
              Button("Cancel") {}.buttonStyle(.keel(.quiet))
              Button("Let them finish") {}.buttonStyle(.keel(.primary))
            }
          }
        }
        .frame(width: 260)
      }
      .environment(\.keelDrawsWindowControls, true)
    }
  }
}
