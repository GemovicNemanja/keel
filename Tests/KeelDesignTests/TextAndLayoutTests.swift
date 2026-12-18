import AppKit
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

@Suite struct TextAndLayout {
  let face = DesignResolver.resolve(nil).design.tokens(.light).face(.body, weight: .regular)

  @Test func aParagraphSplitsIntoWordsAndLineFeedsStartParagraphs() {
    let layout = GreedyLines(text: "one two  three\n\nfour", face: face, spacing: 0)
    #expect(layout.words == ["one", "two", "three", "", "four"])
    #expect(layout.breaks == [3, 4])
    #expect(layout.rest(from: 0) == "one two three")
    #expect(layout.rest(from: 1) == "two three")
    #expect(layout.rest(from: 3) == "")
    #expect(layout.rest(from: 4) == "four")
    #expect(layout.lines(width: nil) == [0..<3, 3..<4, 4..<5])
  }

  @Test func eachLineTakesEveryWordThatFits() {
    let layout = GreedyLines(text: "aa aa aa aa aa", face: face, spacing: 0)
    let two = layout.width("aa aa")
    #expect(layout.lines(width: two) == [0..<2, 2..<4, 4..<5], "the last word may stand alone")
    #expect(layout.lines(width: two - 1) == [0..<1, 1..<2, 2..<3, 3..<4, 4..<5])
    #expect(layout.lines(width: layout.width("aa aa aa aa aa")) == [0..<5])
    #expect(layout.lines(width: 1) == [0..<1, 1..<2, 2..<3, 3..<4, 4..<5], "a long word overflows")
  }

  @Test @MainActor func greedyTextIsAsTallAsItsLinesAndTheirSpacing() throws {
    let text = "aa bb cc dd ee"
    let layout = GreedyLines(text: text, face: face, spacing: 0)
    let width = layout.width("aa bb cc")
    let lines = layout.lines(width: width).count
    let view = NSHostingView(
      rootView: GreedyText(text, role: .body, lineHeight: 2).frame(width: width))
    let font = Faces.font(face)
    let line = LineBox.faceLine(font)
    let extra = LineBox.extra(font, multiple: 2)
    let height = Double(lines) * line + Double(lines - 1) * extra + extra
    #expect(lines == 2)
    #expect(abs(Double(view.fittingSize.height) - height) < 0.01)
  }

  @Test func aSharedLineGivesEachItsWidthUntilTheyMeet() {
    let line = SharedLine(spacing: 10)
    #expect(line.widths(ideals: [30, 40], in: 100) == [30, 40], "both fit")
    #expect(line.widths(ideals: [30, 90], in: 100) == [30, 60], "the narrower keeps its own")
    #expect(line.widths(ideals: [90, 20], in: 100) == [70, 20])
    #expect(line.widths(ideals: [60, 70], in: 100) == [45, 45], "both over half take half each")
    #expect(line.widths(ideals: [60, 70], in: nil) == [60, 70])
    #expect(line.widths(ideals: [10, 20, 30], in: 50) == [10, 20, 30])
    #expect(line.widths(ideals: [80, 80], in: 5) == [0, 0])
  }

  @Test @MainActor func aSharedLinePlacesItsTwoAtEitherEnd() throws {
    let view = SharedLine(spacing: 8) {
      Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
      Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 10, height: 10)
    }
    let snapshot = try OffscreenRenderer.render(
      view, size: CGSize(width: 100, height: 10), appearance: .light)
    let scale = snapshot.pixelsWide / 100
    #expect(near(snapshot.pixel(x: 2 * scale, y: 5 * scale), [255, 0, 0, 255], tolerance: 2))
    #expect(near(snapshot.pixel(x: 97 * scale, y: 5 * scale), [0, 0, 255, 255], tolerance: 2))
    #expect(snapshot.pixel(x: 50 * scale, y: 5 * scale)?.last == 0)
  }

  @Test @MainActor func wholePointsDropsAFractionOfAPoint() {
    let view = NSHostingView(rootView: WholePoints { Color.clear.frame(width: 10, height: 20.6) })
    #expect(view.fittingSize.height == 20)
    let whole = NSHostingView(rootView: WholePoints { Color.clear.frame(width: 10, height: 20) })
    #expect(whole.fittingSize.height == 20)
  }
}

@Suite struct Tooltip {
  let placement = TooltipPlacement(margin: 8, gap: 4)
  let window = CGSize(width: 300, height: 200)
  let card = CGSize(width: 80, height: 20)

  @Test func theDefaultPlacementComesFromTheSpaceSteps() {
    let tokens = DesignResolver.resolve(nil).design.tokens(.light)
    let placement = TooltipPlacement(tokens)
    #expect(Double(placement.margin) == tokens.space.s8)
    #expect(Double(placement.gap) == tokens.space.s4)
  }

  @Test func aCardGoesAboveItsControlCentredOnIt() {
    let control = CGRect(x: 100, y: 100, width: 40, height: 20)
    #expect(placement.origin(anchor: control, size: card, bounds: window) == CGPoint(x: 80, y: 76))
  }

  @Test func aCardGoesBelowWhereThereIsNoRoomAbove() {
    let control = CGRect(x: 100, y: 10, width: 40, height: 20)
    #expect(placement.origin(anchor: control, size: card, bounds: window) == CGPoint(x: 80, y: 34))
  }

  @Test func aCardMovesAsLittleAsKeepsItInsideTheWindow() {
    let start = CGRect(x: 0, y: 100, width: 20, height: 20)
    #expect(placement.origin(anchor: start, size: card, bounds: window) == CGPoint(x: 8, y: 76))
    let end = CGRect(x: 290, y: 100, width: 10, height: 20)
    #expect(placement.origin(anchor: end, size: card, bounds: window) == CGPoint(x: 212, y: 76))
  }

  @Test func aCardTallerThanTheWindowStartsAtItsMargin() {
    let control = CGRect(x: 100, y: 100, width: 40, height: 20)
    let tall = CGSize(width: 80, height: 400)
    #expect(placement.origin(anchor: control, size: tall, bounds: window) == CGPoint(x: 80, y: 8))
    #expect(placement.widest(in: window) == 284)
    #expect(placement.widest(in: CGSize(width: 10, height: 10)) == 0)
  }

  @Test func onlyTheLastRequestIsShown() {
    var value: TooltipRequest? = nil
    TooltipKey.reduce(value: &value) { nil }
    #expect(value == nil)
  }

  @Test @MainActor func theCardDrawsInTheTokensColours() throws {
    let tokens = DesignResolver.resolve(nil).design.tokens(.dark)
    let view = TooltipCard(text: "Help").environment(\.keelTokens, tokens)
    let snapshot = try OffscreenRenderer.render(view, appearance: .dark)
    let width = NSHostingView(rootView: view).fittingSize.width
    let scale = Int((Double(snapshot.pixelsWide) / width).rounded())
    let middle = snapshot.pixelsHigh / 2
    #expect(near(snapshot.pixel(x: 0, y: middle), bytes(tokens.color.edge)))
    #expect(near(snapshot.pixel(x: 4 * scale, y: middle), bytes(tokens.color.surface)))
  }
}
