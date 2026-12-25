import AppKit
import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// Every primitive and the whole glyph set drawn offscreen in light and dark, under the design in
/// force. `make snapshots` sets `KEEL_SNAPSHOTS` to a new folder under the temporary directory and
/// the images land there with an `index.json`, for review beside the canvas; they are evidence,
/// never golden images. Without it the sheets are drawn and checked, and nothing is written.
extension DesignInForce {
  @MainActor @Suite struct Snapshots {
    static let sheets: [(name: String, view: AnyView)] = [
      ("colour-roles", AnyView(ColorSheet())),
      ("data-hues", AnyView(DataSheet())),
      ("type-scale", AnyView(TypeSheet())),
      ("brand-and-type", AnyView(BrandSheet())),
      ("measures", AnyView(MeasureSheet())),
      ("text-and-layout", AnyView(TextSheet())),
      ("tooltip", AnyView(TooltipSheet())),
      ("glyphs", AnyView(GlyphSheet())),
      ("window-chrome", AnyView(WindowSheet())),
      ("window-pages", AnyView(WindowPagesSheet())),
      ("code-and-output", AnyView(CodeAndOutputSheet())),
      ("rows", AnyView(RowSheet())),
      ("buttons", AnyView(ButtonSheet())),
      ("badges-and-notices", AnyView(BadgeSheet())),
      ("split-button-and-menu", AnyView(MenuSheet())),
      ("panels-tables-and-questions", AnyView(PanelSheet())),
      ("switches-fields-and-selects", AnyView(ControlSheet())),
      ("status-icon", AnyView(StatusIconSheet())),
      ("presence-footer", AnyView(PresenceFooterSheet())),
    ]

    @Test func everySheetIsDrawnInLightAndDarkWithNoWindow() throws {
      let folder = ProcessInfo.processInfo.environment["KEEL_SNAPSHOTS"].map {
        URL(fileURLWithPath: $0, isDirectory: true)
      }
      let windows = OffscreenRenderer.windowCount()
      var index: [[String: String]] = []
      for sheet in Self.sheets {
        for appearance in SnapshotAppearance.allCases {
          let view = sheet.view.keelDesign()
          let snapshot = try OffscreenRenderer.render(view, appearance: appearance)
          #expect(snapshot.distinctColors > 3, "\(sheet.name) in \(appearance) draws")
          let file = "\(sheet.name)-\(appearance.rawValue).png"
          if let folder { try snapshot.png.write(to: folder.appendingPathComponent(file)) }
          index.append(["sheet": sheet.name, "appearance": appearance.rawValue, "file": file])
        }
      }
      let stage = try stageSnapshots()
      for (appearance, snapshot) in stage {
        let file = "backdrop-stage-\(appearance.rawValue).png"
        if let folder { try snapshot.png.write(to: folder.appendingPathComponent(file)) }
        index.append(["sheet": "backdrop-stage", "appearance": appearance.rawValue, "file": file])
      }
      for (name, appearance, snapshot) in try menuPanelSnapshots() + menuSnapshots() {
        #expect(snapshot.distinctColors > 3, "\(name) in \(appearance) draws")
        let file = "\(name)-\(appearance.rawValue).png"
        if let folder { try snapshot.png.write(to: folder.appendingPathComponent(file)) }
        index.append(["sheet": name, "appearance": appearance.rawValue, "file": file])
      }
      #expect(OffscreenRenderer.windowCount() == windows)
      if let folder {
        let json = try JSONSerialization.data(
          withJSONObject: index, options: [.prettyPrinted, .sortedKeys])
        try json.write(to: folder.appendingPathComponent("index.json"))
      }
    }

    /// A panel over the backdrop stage, its middle showing the backdrop as glass would see it,
    /// with the design's blur and saturation.
    func stageSnapshots() throws -> [(SnapshotAppearance, Snapshot)] {
      try SnapshotAppearance.allCases.map { appearance in
        let tokens = KeelDesign.resolved.tokens(appearance == .dark ? .dark : .light)
        let size = CGSize(width: 420, height: 260)
        let backdrop = try #require(
          Backdrop(
            size: size, blur: tokens.glass.backdropBlur,
            saturation: tokens.glass.backdropSaturation))
        let panel = CGRect(x: 48, y: 48, width: 324, height: 164)
        let stage = BackdropStage(backdrop) {
          Image(decorative: backdrop.blurred, scale: Backdrop.scale)
            .resizable()
            .frame(width: size.width, height: size.height)
            .offset(x: -panel.minX, y: -panel.minY)
            .frame(width: panel.width, height: panel.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: tokens.glass.menuPanel.radius))
            .offset(x: panel.minX, y: panel.minY)
        }
        return (appearance, try OffscreenRenderer.render(stage, appearance: appearance))
      }
    }
  }
}

/// A labelled sheet of rows, in the design's own type and colours.
struct Sheet<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s12) {
      Text(verbatim: title).keelType(.heading, weight: .semibold)
        .foregroundStyle(Color(tokens.color.ink))
      content()
    }
    .padding(tokens.space.s24)
    .frame(width: 760, alignment: .topLeading)
    .keelDesignCanvas()
  }
}

extension View {
  func keelDesignCanvas() -> some View {
    modifier(CanvasFill())
  }
}

private struct CanvasFill: ViewModifier {
  @Environment(\.keelTokens) private var tokens
  func body(content: Content) -> some View { content.background(Color(tokens.color.canvas)) }
}

private struct Swatch: View {
  let name: String
  let color: DesignColor
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    HStack(spacing: tokens.space.s8) {
      RoundedRectangle(cornerRadius: tokens.radius.sm).fill(Color(color))
        .overlay(
          RoundedRectangle(cornerRadius: tokens.radius.sm)
            .strokeBorder(Color(tokens.color.edge), lineWidth: 1)
        )
        .frame(width: 28, height: 20)
      Text(verbatim: "\(name) \(color.hex)").keelType(.caption)
        .foregroundStyle(Color(tokens.color.body))
    }
  }
}

private struct ColorSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let roles = tokens.color
    let all: [(String, DesignColor)] = [
      ("canvas", roles.canvas), ("surface", roles.surface), ("inset", roles.inset),
      ("raised", roles.raised), ("edge", roles.edge), ("control-edge", roles.controlEdge),
      ("ink", roles.ink), ("body", roles.body), ("muted", roles.muted), ("action", roles.action),
      ("action-text", roles.actionText), ("accent", roles.accent), ("accent-bg", roles.accentBg),
      ("ok", roles.ok), ("ok-bg", roles.okBg), ("warn", roles.warn), ("warn-bg", roles.warnBg),
      ("danger", roles.danger), ("danger-bg", roles.dangerBg),
      ("danger-border", roles.dangerBorder), ("danger-fill", roles.dangerFill),
      ("on-danger", roles.onDanger), ("paper-border", roles.paperBorder),
      ("paper-ink", roles.paperInk),
    ]
    Sheet(title: "Colour roles") {
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading) {
        ForEach(all, id: \.0) { Swatch(name: $0.0, color: $0.1) }
      }
    }
  }
}

private struct DataSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let data = tokens.data
    Sheet(title: "Data hues and heat ramps") {
      ForEach(data.hueOrder, id: \.self) { hue in
        HStack(spacing: tokens.space.s4) {
          Swatch(name: hue.rawValue, color: data.hue(hue)).frame(width: 200, alignment: .leading)
          ForEach(Array(data.heat(hue).enumerated()), id: \.offset) { step in
            RoundedRectangle(cornerRadius: tokens.radius.sm).fill(Color(step.element))
              .frame(width: 20, height: 20)
          }
        }
      }
      HStack(spacing: tokens.space.s16) {
        Swatch(name: "grid", color: data.grid)
        Swatch(name: "goal", color: data.goal)
        Swatch(name: "empty", color: data.empty)
      }
      HStack(spacing: tokens.space.s16) {
        Swatch(name: "missing", color: data.missing)
        Swatch(name: "missing-ring", color: data.missingRing)
      }
    }
  }
}

private struct TypeSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Type scale") {
      ForEach(TypeRole.allCases, id: \.self) { role in
        HStack(alignment: .firstTextBaseline, spacing: tokens.space.s12) {
          ForEach(TypeWeight.allCases, id: \.self) { weight in
            Text(verbatim: role == .section ? "SECTION" : "\(role.rawValue) 1,234")
              .keelType(role, weight: weight)
              .foregroundStyle(Color(tokens.color.ink))
          }
        }
      }
    }
  }
}

private struct MeasureSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let space = tokens.space
    let steps: [(String, Double)] = [
      ("2", space.s2), ("4", space.s4), ("6", space.s6), ("8", space.s8), ("10", space.s10),
      ("12", space.s12), ("16", space.s16), ("20", space.s20), ("24", space.s24),
    ]
    let radii: [(String, Double)] = [
      ("sm", tokens.radius.sm), ("md", tokens.radius.md), ("lg", tokens.radius.lg),
      ("xl", tokens.radius.xl),
    ]
    Sheet(title: "Spacing and radii") {
      ForEach(steps, id: \.0) { step in
        HStack(spacing: tokens.space.s8) {
          Text(verbatim: "space.\(step.0)").keelType(.caption)
            .foregroundStyle(Color(tokens.color.muted)).frame(width: 80, alignment: .leading)
          Rectangle().fill(Color(tokens.color.accent)).frame(width: step.1 * 4, height: step.1)
        }
      }
      HStack(spacing: tokens.space.s16) {
        ForEach(radii, id: \.0) { radius in
          RoundedRectangle(cornerRadius: radius.1)
            .fill(Color(tokens.color.surface))
            .overlay(
              RoundedRectangle(cornerRadius: radius.1)
                .strokeBorder(Color(tokens.color.edge), lineWidth: 1)
            )
            .overlay(Text(verbatim: radius.0).keelType(.caption))
            .frame(width: 72, height: 48)
        }
      }
    }
  }
}

private struct TextSheet: View {
  @Environment(\.keelTokens) private var tokens
  let sentence =
    "A paragraph broken greedily: each line takes every word that fits, and a last line may hold one word alone."

  var body: some View {
    Sheet(title: "Text and layout") {
      Text(verbatim: "Greedy text at 1.6, beside SwiftUI's own text at the same width")
        .keelType(.caption).foregroundStyle(Color(tokens.color.muted))
      HStack(alignment: .top, spacing: tokens.space.s24) {
        GreedyText(sentence, role: .body, lineHeight: 1.6)
          .foregroundStyle(Color(tokens.color.body))
          .frame(width: 240, alignment: .leading)
        Text(verbatim: sentence).keelType(.body, lineHeight: 1.6)
          .foregroundStyle(Color(tokens.color.body))
          .frame(width: 240, alignment: .leading)
      }
      Text(verbatim: "Shared lines: both fit, then the narrower keeps its own width")
        .keelType(.caption).foregroundStyle(Color(tokens.color.muted))
      ForEach(["Short", "A much longer label that cannot fit beside its value at all"], id: \.self)
      {
        label in
        SharedLine(spacing: tokens.space.s12) {
          Text(verbatim: label).keelType(.body).lineLimit(1)
          Text(verbatim: "Value 42").keelType(.body, weight: .medium).lineLimit(1)
        }
        .foregroundStyle(Color(tokens.color.ink))
        .frame(width: 320)
        .padding(.vertical, tokens.space.s4)
        .overlay(alignment: .bottom) { Rectangle().fill(Color(tokens.color.edge)).frame(height: 1) }
      }
      WholePoints {
        Text(verbatim: "Whole points: this block measures to the point below its height")
          .keelType(.body, lineHeight: 1.45)
          .foregroundStyle(Color(tokens.color.body))
      }
    }
  }
}

private struct TooltipSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Tooltip") {
      let window = CGSize(width: 480, height: 140)
      let controls = [
        CGRect(x: 40, y: 90, width: 28, height: 28), CGRect(x: 220, y: 12, width: 28, height: 28),
        CGRect(x: 444, y: 90, width: 28, height: 28),
      ]
      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: tokens.radius.lg).fill(Color(tokens.color.surface))
        ForEach(Array(controls.enumerated()), id: \.offset) { item in
          RoundedRectangle(cornerRadius: tokens.radius.md)
            .strokeBorder(Color(tokens.color.controlEdge), lineWidth: 1)
            .frame(width: item.element.width, height: item.element.height)
            .offset(x: item.element.minX, y: item.element.minY)
          TooltipLayout(anchor: item.element, placement: TooltipPlacement(tokens)) {
            TooltipCard(text: ["Above, centred", "Below: no room above", "Moved in"][item.offset])
          }
        }
      }
      .frame(width: window.width, height: window.height)
    }
  }
}

private struct GlyphSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Glyphs at 16 and 20") {
      LazyVGrid(
        columns: Array(repeating: GridItem(.fixed(120), alignment: .leading), count: 4),
        alignment: .leading, spacing: tokens.space.s8
      ) {
        ForEach(KeelGlyph.allCases, id: \.self) { glyph in
          HStack(spacing: tokens.space.s6) {
            GlyphView(glyph, size: 16, color: Color(tokens.color.ink))
            GlyphView(glyph, size: 20, color: Color(tokens.color.muted))
            Text(verbatim: glyph.rawValue).keelType(.caption)
              .foregroundStyle(Color(tokens.color.body)).lineLimit(1)
          }
        }
      }
    }
  }
}
