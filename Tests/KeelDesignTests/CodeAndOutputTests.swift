import AppKit
import Foundation
import KeelDesignConfig
import KeelSnapshots
import KeelText
import SwiftUI
import Testing

@testable import KeelDesign

/// Code, diffs and captured output, laid out and read with no window.
@MainActor @Suite struct CodeAndOutput {
  let light = DefaultDesign.resolved.tokens(.light)
  let words = KeelDiffWords(
    removed: "Removed", added: "Added", gapMark: "...", gap: "Unchanged lines left out")

  func fitting(_ view: some View, width: CGFloat) -> CGSize {
    NSHostingView(
      rootView: KeelCanvasWidth(width: width) { view }.environment(\.keelTokens, light)
    ).fittingSize
  }

  /// A token of `length` characters with no space to break at, as a path or a key is.
  func token(_ length: Int) -> String {
    String(String(repeating: "segment_", count: length / 8 + 1).prefix(length))
  }

  @Test func aLinesLeadingSpacesBecomeItsIndent() {
    #expect(WrappedLine.indent("    echo").columns == 4)
    #expect(WrappedLine.indent("\techo").columns == 4)
    #expect(WrappedLine.indent("  \t echo") == (7, "echo"))
    #expect(WrappedLine.indent("echo  ").columns == 0)
  }

  @Test func theNumbersColumnFitsItsWidestNumber() {
    let advance = light.monoAdvance()
    #expect(advance > 0)
    let few = (1...9).map { KeelCodeLine(number: $0, text: "x") }
    #expect(
      KeelCodeLines.numbersWidth(few, advance: advance, least: 12) == max(12, advance.rounded(.up)))
    let many = (1...1200).map { KeelCodeLine(number: $0, text: "x") }
    #expect(
      KeelCodeLines.numbersWidth(many, advance: advance, least: 12) == (4 * advance).rounded(.up))
  }

  /// Code wraps inside its room, and a wrapped line takes more rows rather than more width;
  /// output keeps each line whole and scrolls across inside its box, which keeps its width.
  @Test func codeWrapsInsideItsRoomAndOutputScrollsInsideItsBox() {
    let short = fitting(KeelCodeLines([KeelCodeLine(number: 1, text: "echo")]), width: 300)
    let long = fitting(KeelCodeLines([KeelCodeLine(number: 1, text: token(300))]), width: 300)
    #expect(long.width == 300 && short.width == 300)
    #expect(long.height > short.height + 10, "the long line wraps onto more rows")
    let diff = LineDiff(before: ["a", token(300)], after: ["a", "b"])
    let lines = fitting(
      KeelDiffLines(
        diff.hunks(context: 1), before: ["a", token(300)], after: ["a", "b"], words: words),
      width: 300)
    #expect(lines.width == 300)
    let output = fitting(
      KeelOutputLines(
        [
          .line(number: nil, text: "short", isError: false),
          .line(number: nil, text: token(300), isError: true),
        ],
        errorLabel: "Error output"),
      width: 300)
    #expect(output.width == 300)
  }

  /// Each row of a diff is drawn with its mark and said as removed or added in the app's words;
  /// the gap row shows its mark and says its words.
  @Test func aDiffLineIsSaidAsRemovedOrAddedInTheAppsWords() {
    let before = ["one", "two", "three"]
    let after = ["one", "2", "three"]
    let rows = LineDiff(before: before, after: after).hunks(context: 1)
    let shown = rows.map { KeelDiffLines.shown($0, before: before, after: after, words: words) }
    #expect(shown.map(\.mark) == ["", "-", "+", ""])
    #expect(shown.map(\.announcement) == ["one", "Removed, two", "Added, 2", "three"])
    let gap = KeelDiffLines.shown(.gap(from: 4), before: before, after: after, words: words)
    #expect(
      gap == .init(mark: "", text: "...", change: nil, announcement: "Unchanged lines left out"))
    let past = KeelDiffLines.shown(rows[2], before: [], after: [], words: words)
    #expect(past.text == "" && past.mark == "+", "an index past its version reads as empty")
  }

  /// An output line is drawn after its number with every invisible character as its escape, an
  /// empty one keeps its height, and an error line is said after the app's words.
  @Test func outputIsDrawnInertAndAnErrorLineSaidInTheAppsWords() {
    let coloured = KeelOutputEntry.line(number: 3, text: "\u{1b}[31mred\u{202e}", isError: true)
    #expect(KeelOutputLines.drawn(coloured) == "3 \\x1b[31mred\\u{202e}")
    #expect(
      KeelOutputLines.announcement(coloured, errorLabel: "Error output")
        == "Error output: \\x1b[31mred\\u{202e}")
    #expect(KeelOutputLines.drawn(.line(number: nil, text: "", isError: false)) == " ")
    #expect(KeelOutputLines.drawn(.line(number: nil, text: "a\tb", isError: false)) == "a\tb")
    #expect(
      KeelOutputLines.announcement(.gap("12 bytes lost"), errorLabel: "Error output")
        == "12 bytes lost")
  }

  /// A removed line sits on the danger fill and an added one on the success fill; an error line
  /// of output on the danger fill across its box.
  @Test func changedAndErrorLinesSitOnTheirFills() throws {
    let roles = light.color
    func pixel(_ view: some View, row: Int, of rows: Int) throws -> [UInt8]? {
      let shot = try OffscreenRenderer.render(
        view.environment(\.keelTokens, light), size: CGSize(width: 300, height: CGFloat(rows) * 40),
        appearance: .light)
      return shot.pixel(x: shot.pixelsWide - 4, y: shot.pixelsHigh * (2 * row + 1) / (2 * rows))
    }
    let diff = KeelDiffLines(
      LineDiff(before: ["a"], after: ["b"]).hunks(context: 0),
      before: ["a"], after: ["b"], words: words, lineHeight: 2.6
    )
    .frame(height: 80, alignment: .top)
    #expect(near(try pixel(diff, row: 0, of: 2), roles.dangerBg.over(roles.inset)))
    #expect(near(try pixel(diff, row: 1, of: 2), roles.okBg.over(roles.inset)))
    let output = KeelOutputLines(
      [.line(number: nil, text: "failed", isError: true)], errorLabel: "Error output",
      lineHeight: 2.6
    )
    .frame(height: 40, alignment: .top)
    #expect(near(try pixel(output, row: 0, of: 1), roles.dangerBg.over(roles.inset)))
  }
}

extension DesignColor {
  /// This colour composited over `ground`, which is opaque, as a snapshot reports a pixel.
  func over(_ ground: DesignColor) -> [UInt8] {
    func mix(_ top: UInt8, _ bottom: UInt8) -> UInt8 {
      UInt8((Double(top) * alpha + Double(bottom) * (1 - alpha)).rounded())
    }
    return [mix(red, ground.red), mix(green, ground.green), mix(blue, ground.blue), 255]
  }
}

/// Code with its numbers, a diff with a gap row, and output with an error line and a gap, as one
/// sheet.
struct CodeAndOutputSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let before = ["name: sample", "steps:", "  - read", "  - write", "  - check", "end"]
    let after = ["name: sample", "steps:", "  - read", "  - write twice", "  - check", "end"]
    Sheet(title: "Code and output") {
      KeelCodeLines(
        [
          KeelCodeLine(number: 1, text: "for file in *.md; do"),
          KeelCodeLine(
            number: 2,
            text:
              "    echo \"a line long enough to wrap under its own start, and never under the numbers beside it, however far it runs\""
          ),
          KeelCodeLine(number: 10, text: "done"),
        ], lineHeight: 2)
      KeelDiffLines(
        LineDiff(before: before, after: after).hunks(context: 1), before: before, after: after,
        words: KeelDiffWords(removed: "Removed", added: "Added", gapMark: "...", gap: "Left out"),
        lineHeight: 2)
      KeelOutputLines(
        [
          .line(number: 1, text: "reading 3 files", isError: false),
          .line(number: 2, text: "warning: one file is empty", isError: true),
          .gap("40 bytes were not kept"),
        ], errorLabel: "Error output", lineHeight: 2)
    }
  }
}
