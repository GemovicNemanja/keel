import AppKit
import Foundation
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelDesign

/// The badge's sizes and styles, the measured notice, the inset panel, the table and its header,
/// the check list, the question asked in place, the flow layout and the line of parts.
@Suite struct PanelPartColours {
  @Test func everyBadgeStyleKeepsItsWordLegible() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for tone in StatusTone.allCases {
        for style in KeelBadge.Style.allCases {
          let look = KeelBadge.look(tone, style, roles)
          let ratio = contrast(look.ink, on: look.fill, over: roles.surface)
          #expect(ratio >= 4.5, "\(tone) \(style) in \(appearance): \(ratio)")
        }
      }
    }
  }

  @Test func eachStyleTakesItsRoles() throws {
    let roles = try tokens(.light).color
    #expect(KeelBadge.look(.neutral, .outlined, roles) == (roles.muted, roles.surface, roles.edge))
    #expect(KeelBadge.look(.neutral, .remark, roles) == (roles.body, roles.raised, nil))
    #expect(KeelBadge.look(.ok, .remark, roles) == (roles.ok, roles.okBg, nil))
    #expect(KeelBadge.look(.warn, .filled, roles) == (roles.warn, roles.warnBg, nil))
  }

  @Test func aQuestionsWordsReadOnTheDangerBackground() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      #expect(contrast(roles.ink, on: roles.dangerBg, over: roles.surface) >= 4.5)
      #expect(contrast(roles.body, on: roles.dangerBg, over: roles.surface) >= 4.5)
      // A table's header: its words in the body role on the raised fill.
      #expect(contrast(roles.body, on: roles.raised, over: roles.surface) >= 4.5)
      // A check list's marks and words.
      for ink in [roles.ok, roles.muted, roles.body] {
        #expect(contrast(ink, on: nil, over: roles.surface) >= 4.5)
      }
    }
  }

  @Test func aLineOfPartsColoursEachPartAndReadsAsOneText() throws {
    let tokens = try tokens(.dark)
    let roles = tokens.color
    let parts: [KeelPartsText.Part] = [
      .words("Ran "), .quoted("build.sh"), .words(", "), .toned("failed", .danger),
      .words(", "), .accented("proposed"),
    ]
    #expect(KeelPartsText.plain(parts) == "Ran build.sh, failed, proposed")
    let line = KeelPartsText.attributed(parts, role: .caption, color: \.muted, tokens)
    let runs = line.runs.map { (String(line[$0.range].characters), $0.foregroundColor) }
    #expect(runs.map(\.0) == ["Ran ", "build.sh", ", ", "failed", ", ", "proposed"])
    #expect(runs[0].1 == Color(roles.muted))
    #expect(runs[1].1 == Color(roles.muted))
    #expect(runs[3].1 == Color(roles.danger))
    #expect(runs[5].1 == Color(roles.accent))
    #expect(line.runs.filter { $0.font != nil }.count == 1, "only the quoted part changes face")
  }
}

@MainActor @Suite struct PanelPartMeasures {
  /// The view's fitting width and height, to a hundredth of a point.
  func size(_ view: some View, _ tokens: DesignTokens) -> (width: Double, height: Double) {
    let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    return ((size.width * 100).rounded() / 100, (size.height * 100).rounded() / 100)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func badgesFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let line = tokens.line(.section, weight: .medium)
    let first = size(KeelBadge("Ready", tone: .ok), tokens)
    let regular = size(KeelBadge("Ready", tone: .ok, size: .regular), tokens)
    #expect(regular.height == line + 2 * space.s4)
    #expect(regular.width - first.width == 0)
    let compact = size(KeelBadge("Ready", tone: .ok, size: .compact), tokens)
    #expect(compact.height == line + 2 * space.s2)
    #expect(regular.width - compact.width == 2 * (space.s8 - space.s6))
    let outlined = size(KeelBadge("Default", size: .compact, style: .outlined), tokens)
    let filled = size(KeelBadge("Default", size: .compact), tokens)
    #expect(outlined.height - filled.height == 2 && outlined.width - filled.width == 2)
    let glyph = size(KeelBadge("Ready", tone: .ok, glyph: .check, size: .regular), tokens)
    #expect(glyph.width - regular.width == line + space.s6)
    #expect(glyph.height == regular.height)
    let dot = size(KeelBadge("Ready", tone: .ok, dot: true, size: .regular), tokens)
    #expect(dot.width - regular.width == space.s6 + space.s6)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func aMeasuredNoticeFollowsItsLineAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let glyphed = size(KeelNotice("A note", glyph: .infoCircle, lineHeight: nil), tokens).height
    #expect(glyphed == max(16, tokens.line(.caption)) + 2 * (space.s10 + 1))
    let bare = size(KeelNotice("A note", glyph: nil, lineHeight: nil), tokens).height
    #expect(bare == tokens.line(.caption) + 2 * (space.s16 + 1))
    let caption = tokens.type.size.caption
    let led = size(KeelNotice("A note", glyph: nil, lineHeight: 1.67), tokens).height
    #expect(abs(led - (1.67 * caption + 2 * (space.s16 + 1))) <= 1, "to the pixel")
    // The first form keeps its measures.
    let first = size(KeelNotice("A note", glyph: .infoCircle), tokens).height
    #expect(first == tokens.line(.caption) + 2 * space.s10)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func tablesAndQuestionsFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let rowHeight = 40.0
    let rows = ["a", "b", "c"]
    let table = size(
      KeelTable(rows, id: \.self) { _ in Color.clear.frame(height: rowHeight) }.frame(width: 300),
      tokens)
    // Three rows, a hairline under the first two, inside the pane.
    #expect(table.height == 3 * rowHeight + 2)
    let header = size(KeelTableHeader { Text(verbatim: "Name") }, tokens).height
    #expect(header == tokens.line(.caption, weight: .medium) + 2 * space.s10 + 1)
    let list = size(
      KeelCheckList([.init("Reads files", passed: true), .init("Writes files", passed: false)])
        .frame(width: 300), tokens
    ).height
    #expect(list == 2 * max(16, tokens.line(.body)) + space.s12)
    let words = tokens.line(.body, weight: .medium) + tokens.line(.caption)
    for place in KeelQuestionPlace.allCases {
      let measure = KeelQuestionInPlace<EmptyView>.measure(place, space)
      let height = size(
        KeelQuestionInPlace("Remove it?", message: "It moves to the bin.", place: place) {
          Color.clear.frame(width: 60, height: 20)
        }
        .frame(width: 400), tokens
      ).height
      let rule: Double = place == .table || place == .window ? 1 : 0
      #expect(
        height == words + measure.words + measure.buttons + 20 + 2 * measure.down + rule,
        "\(place)")
    }
  }

  @Test func theFlowLayoutWrapsWhatDoesNotFit() {
    let layout = KeelFlowLayout(spacing: 8)
    let sizes = [
      CGSize(width: 40, height: 20), CGSize(width: 40, height: 28), .init(width: 40, height: 20),
    ]
    #expect(layout.rows(sizes, width: 200).map(\.indices) == [[0, 1, 2]])
    #expect(layout.rows(sizes, width: 88).map(\.indices) == [[0, 1], [2]])
    #expect(layout.rows(sizes, width: 87).map(\.indices) == [[0], [1], [2]])
    #expect(layout.rows(sizes, width: 88).map(\.height) == [28, 20])
    let flowed = NSHostingView(
      rootView: KeelFlowLayout(spacing: 8) {
        ForEach(0..<3, id: \.self) { _ in Color.clear.frame(width: 40, height: 20) }
      }
      .frame(width: 88)
    ).fittingSize
    #expect(flowed.height == 48)
  }
}
