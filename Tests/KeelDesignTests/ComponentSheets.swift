import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// The menu panel over the backdrop stage in light and dark: as glass over the backdrop, as the
/// app lays it with no backdrop (its tint alone, the system's panel drawing the material, the
/// corner and the shadow, which offscreen drawing has not), with Reduce Transparency, with
/// Increase Contrast, and with glass off.
extension DesignInForce.Snapshots {
  func menuPanelSnapshots() throws -> [(String, SnapshotAppearance, Snapshot)] {
    let variants: [(String, GlassOverrides, Bool)] = [
      ("menu-panel-glass", GlassOverrides(), true),
      ("menu-panel-host", GlassOverrides(), false),
      ("menu-panel-reduce-transparency", GlassOverrides(reduceTransparency: true), true),
      ("menu-panel-increase-contrast", GlassOverrides(increaseContrast: true), true),
    ]
    var shots: [(String, SnapshotAppearance, Snapshot)] = []
    for appearance in SnapshotAppearance.allCases {
      for (name, overrides, backdrop) in variants {
        shots.append((name, appearance, try menu(appearance, overrides, backdrop: backdrop)))
      }
    }
    defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
    KeelDesign.register(configuration: try configuration(#""glass": {"surfaces": []}"#))
    for appearance in SnapshotAppearance.allCases {
      shots.append(
        ("menu-panel-glass-off", appearance, try menu(appearance, GlassOverrides(), backdrop: true))
      )
    }
    return shots
  }

  func menu(_ appearance: SnapshotAppearance, _ overrides: GlassOverrides, backdrop: Bool) throws
    -> Snapshot
  {
    let tokens = KeelDesign.resolved.tokens(appearance == .dark ? .dark : .light)
    let image = try #require(
      Backdrop(
        size: CGSize(width: 440, height: 400), blur: tokens.glass.backdropBlur,
        saturation: tokens.glass.backdropSaturation))
    let stage = BackdropStage(image) { MenuSample().keelGlass(.menuPanel).padding(36) }
    let view = Group {
      if backdrop { stage.keelGlassBackdrop(image.blurred, size: image.size) } else { stage }
    }
    return try OffscreenRenderer.render(
      view.keelDesign().environment(\.keelGlassOverrides, overrides), appearance: appearance)
  }
}

/// What a menu panel might hold: rows, badges, a status line, its switch and its links.
private struct MenuSample: View {
  @State private var mode = "System"
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let roles = tokens.color
    VStack(alignment: .leading, spacing: tokens.space.s4) {
      HStack {
        Text(verbatim: "Thursday").keelType(.heading, weight: .semibold)
          .foregroundStyle(Color(roles.ink))
        Spacer()
        KeelBadge("2 waiting", tone: .warn)
      }
      .padding(tokens.space.s8)
      KeelListRow("First row", detail: "Updated 2 min ago", glyph: .list, selected: true) {
        KeelBadge("Done", tone: .ok, glyph: .check)
      }
      KeelListRow("Second row", detail: "Waiting", glyph: .recent) {
        Button("Run") {}.buttonStyle(.keel(.secondary, size: .small))
      }
      KeelStatusLine("Last check failed", tone: .danger, glyph: .warning)
        .padding(.horizontal, tokens.space.s12)
      Rectangle().fill(Color(roles.edge)).frame(height: 1).padding(.vertical, tokens.space.s4)
      HStack(spacing: tokens.space.s10) {
        GlyphView(.contrast, size: 20, color: Color(roles.muted))
        Text(verbatim: "Appearance").keelType(.body).foregroundStyle(Color(roles.body))
        Spacer()
        KeelSegmentedSwitch("Appearance", selection: $mode, options: ["System", "Light", "Dark"]) {
          $0
        }
      }
      .padding(.horizontal, tokens.space.s8)
      KeelFooterLink("Settings", glyph: .settings) {}
      KeelFooterLink("Quit", glyph: .logOut) {}
    }
    .padding(tokens.space.s8)
    .frame(width: 368)
  }
}

struct WindowSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.xl)
    Sheet(title: "Window chrome") {
      VStack(spacing: 0) {
        KeelTitleBar("Window title", leading: { EmptyView() }) {
          KeelIconButton(.settings, label: "Settings") {}
        }
        HStack(spacing: 0) {
          KeelSidebar {
            KeelListRow("Overview", glyph: .grid, selected: true)
            KeelListRow("Files", glyph: .folder)
            KeelListRow("Recent", glyph: .recent)
          }
          .frame(width: 180)
          KeelScrollingBody {
            VStack(alignment: .leading, spacing: tokens.space.s16) {
              KeelPanel {
                VStack(spacing: tokens.space.s12) {
                  KeelFactRow("State") { KeelBadge("Active", tone: .ok) }
                  KeelFactRow("Kind", value: "Plain text")
                  KeelFactRow("File", value: "sample-file.md", quoted: true)
                }
                .padding(tokens.space.s16)
              }
              KeelNotice("A quiet note at the top of a pane.", glyph: .infoCircle)
            }
            .padding(tokens.space.s24)
          }
        }
        .frame(height: 260)
        .background(Color(tokens.color.canvas))
        KeelFooter {
          KeelFooterLink("Copy details", glyph: .copy) {}
        } trailing: {
          Button("Cancel") {}.buttonStyle(.keel(.quiet))
          Button("Save") {}.buttonStyle(.keel(.primary))
        }
      }
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
      KeelSheet("Remove this item?") {
        Text(verbatim: "It moves to the bin, where it can be restored.").keelType(.body)
          .foregroundStyle(Color(tokens.color.body))
      } buttons: {
        Button("Cancel") {}.buttonStyle(.keel(.secondary))
        Button("Remove") {}.buttonStyle(.keel(.destructive))
      }
      .frame(width: 420)
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
    }
  }
}

struct RowSheet: View {
  @State private var choice = 1
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Rows") {
      KeelPanel {
        VStack(spacing: 0) {
          KeelListRow("A plain row")
          KeelListRow("With a detail", detail: "Second line in the caption role", glyph: .file)
          KeelListRow("Selected", glyph: .circleCheck, selected: true)
          KeelListRow("With an accessory", glyph: .link) {
            KeelIconButton(.externalLink, label: "Open") {}
          }
        }
        .padding(tokens.space.s4)
      }
      KeelPanel {
        VStack(spacing: tokens.space.s12) {
          KeelFactRow("A fact", value: "Its value in words")
          KeelFactRow("A property", value: "quoted-value", quoted: true)
          KeelFactRow("A toned value") { KeelBadge("Needs a look", tone: .warn) }
        }
        .padding(tokens.space.s16)
      }
      HStack(spacing: tokens.space.s16) {
        Text(verbatim: "A switch in a window").keelType(.body)
          .foregroundStyle(Color(tokens.color.body))
        KeelSegmentedSwitch("Choice", selection: $choice, options: [1, 2, 3]) { "Option \($0)" }
      }
    }
  }
}

struct ButtonSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Buttons, on and off") {
      ForEach(KeelButtonStyle.Role.allCases, id: \.self) { role in
        HStack(spacing: tokens.space.s12) {
          Text(verbatim: role.rawValue).keelType(.caption)
            .foregroundStyle(Color(tokens.color.muted)).frame(width: 90, alignment: .leading)
          ForEach(KeelButtonStyle.Size.allCases, id: \.self) { size in
            Button("Continue") {}.buttonStyle(.keel(role, size: size))
            Button("Continue") {}.buttonStyle(.keel(role, size: size)).disabled(true)
          }
        }
      }
      HStack(spacing: tokens.space.s12) {
        Button("Confirm") {}.buttonStyle(.keel(.primary, glyph: .fingerprint, glyphSize: 15))
        Button("Add folder") {}.buttonStyle(.keel(.secondary, glyph: .folderPlus, glyphSize: 18))
        Button("Allow") {}.buttonStyle(.keel(.secondary, size: .small, glyph: .fingerprint))
        Button("Stop") {}.buttonStyle(.keel(.destructive, size: .compact, glyph: .square))
        Button("Confirm") {}.buttonStyle(.keel(.primary, glyph: .fingerprint)).disabled(true)
      }
      HStack(spacing: tokens.space.s12) {
        KeelIconButton(.pencil, label: "Edit") {}
        KeelIconButton(.delete, label: "Delete", destructive: true) {}
        KeelIconButton(.play, label: "Run") {}.disabled(true)
        KeelIconButton(.circleCheck, label: "Enable", role: .emphasized, help: "Turn it on") {}
        KeelIconButton(.square, label: "Stop", role: .standard, size: .compact) {}
        KeelIconButton(.delete, label: "Delete", role: .destructive, size: .compact) {}
          .disabled(true)
        KeelFooterLink("Footer link", glyph: .externalLink) {}
        Button {
        } label: {
          Text(verbatim: "Whole-label button").keelType(.body)
            .foregroundStyle(Color(tokens.color.body))
        }
        .buttonStyle(.wholeLabel)
      }
    }
  }
}

struct BadgeSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Badges, notices and status lines") {
      ForEach(StatusTone.allCases, id: \.self) { tone in
        HStack(spacing: tokens.space.s12) {
          KeelBadge(tone.rawValue.capitalized, tone: tone)
          KeelBadge("With a glyph", tone: tone, glyph: tone == .danger ? .close : .check)
          KeelStatusLine("A \(tone.rawValue) status line", tone: tone, glyph: .infoCircle)
        }
      }
      ForEach(StatusTone.allCases, id: \.self) { tone in
        KeelNotice(
          "A \(tone.rawValue) notice, whose words wrap onto a second line when the pane is too narrow to hold them on one.",
          tone: tone, glyph: tone == .neutral ? .infoCircle : .warning
        )
        .frame(width: 520)
      }
    }
  }
}

/// A split button, on and off, and the menu it shows, drawn open beside it.
struct MenuSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Sheet(title: "Split button and menu") {
      HStack(spacing: tokens.space.s12) {
        KeelSplitButton("Hand off", glyph: .terminal, menuShown: .constant(false), action: {}) {
          EmptyView()
        }
        KeelSplitButton("Hand off", menuShown: .constant(false), action: {}) { EmptyView() }
          .disabled(true)
      }
      MenuListSample()
        .frame(width: 300)
        .clipShape(RoundedRectangle(cornerRadius: tokens.radius.lg))
        .overlay(
          RoundedRectangle(cornerRadius: tokens.radius.lg)
            .strokeBorder(Color(tokens.color.edge), lineWidth: 1))
    }
  }
}

/// A split button's menu: two groups of targets, the default one selected and badged, a copy
/// item and a checkbox item.
private struct MenuListSample: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let roles = tokens.color
    KeelMenuList {
      KeelMenuGroupLabel("Starts right away")
      KeelMenuItem(selected: true, action: {}) {
        HStack(spacing: tokens.space.s8) {
          Text(verbatim: "First target").keelType(.body).foregroundStyle(Color(roles.ink))
            .frame(maxWidth: .infinity, alignment: .leading)
          KeelBadge("Default")
        }
      }
      KeelMenuItem(action: {}) {
        Text(verbatim: "Second target").keelType(.body).foregroundStyle(Color(roles.body))
      }
      KeelMenuGroupLabel("Opens ready to send")
      KeelMenuItem(action: {}) {
        Text(verbatim: "Third target").keelType(.body).foregroundStyle(Color(roles.body))
      }
      KeelMenuDivider()
      KeelMenuItem(action: {}) {
        HStack(spacing: tokens.space.s8) {
          GlyphView(.copy, size: 16, color: Color(roles.muted))
          Text(verbatim: "Copy the prompt").keelType(.body).foregroundStyle(Color(roles.body))
        }
      }
      KeelMenuDivider()
      KeelMenuItem(action: {}) {
        HStack(spacing: tokens.space.s8) {
          KeelCheckbox(isOn: true)
          Text(verbatim: "Ask each time").keelType(.body).foregroundStyle(Color(roles.body))
        }
      }
      KeelMenuItem(action: {}) {
        HStack(spacing: tokens.space.s8) {
          KeelCheckbox(isOn: false)
          Text(verbatim: "Remember the choice").keelType(.body)
            .foregroundStyle(Color(roles.body))
        }
      }
    }
  }
}

/// Badges in every size and style, measured notices, a table with its header, a check list, a
/// code pane, the questions asked in place, a flow of badges and a line of parts.
struct PanelSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let roles = tokens.color
    Sheet(title: "Panels, tables and questions") {
      HStack(spacing: tokens.space.s8) {
        KeelBadge("Ready", tone: .ok, glyph: .check, size: .regular)
        KeelBadge("Waiting", tone: .warn, dot: true, size: .regular)
        KeelBadge("Saved", tone: .ok, size: .compact)
        KeelBadge("Default", size: .compact, style: .outlined)
        KeelBadge("Made for you", size: .regular, style: .remark)
        KeelBadge("Failed", tone: .danger, glyph: .close, size: .regular)
      }
      KeelNotice(
        "A quiet note at the top of a pane, in its own line height.", glyph: .key, lineHeight: 1.67
      )
      .frame(width: 520)
      KeelNotice("A note with no glyph sits its words at the top.", glyph: nil, lineHeight: 1.67)
        .frame(width: 520)
      VStack(spacing: 0) {
        KeelTableHeader {
          Text(verbatim: "Name").frame(maxWidth: .infinity, alignment: .leading)
          Text(verbatim: "State")
        }
        KeelTable(["First", "Second", "Third"], id: \.self) { name in
          HStack {
            Text(verbatim: name).keelType(.body).foregroundStyle(Color(roles.ink))
            Spacer()
            KeelIconButton(.pencil, label: "Edit") {}
          }
          .padding(.horizontal, tokens.space.s20)
          .padding(.vertical, tokens.space.s12)
        }
      }
      .frame(width: 520)
      KeelPanel {
        KeelCheckList([
          .init("Reads the files it was given", passed: true),
          .init("Changes nothing outside its folder", passed: true),
          .init("Reaches the network", passed: false),
        ])
        .padding(.horizontal, tokens.space.s20)
        .padding(.vertical, tokens.space.s16)
      }
      .frame(width: 520)
      KeelInsetPanel {
        Text(verbatim: "make check\nswift test --filter Design").keelType(.mono)
          .foregroundStyle(Color(roles.body)).padding(tokens.space.s16)
      }
      .frame(width: 520)
      ForEach(KeelQuestionPlace.allCases, id: \.self) { place in
        KeelQuestionInPlace(
          "Remove this item?", message: "It moves to the bin, where it can be restored.",
          place: place
        ) {
          Button("Cancel") {}.buttonStyle(.keel(.secondary, size: .small))
          Button("Remove") {}.buttonStyle(.keel(.destructive, size: .small))
        }
        .frame(width: 520)
      }
      KeelFlowLayout(spacing: tokens.space.s6) {
        ForEach(
          ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun", "Every day", "Weekdays"], id: \.self
        ) {
          KeelBadge($0, size: .regular)
        }
      }
      .frame(width: 260, alignment: .leading)
      KeelPartsText([
        .words("Ran "), .quoted("build.sh"), .words(" at 9:00, "), .toned("failed", .danger),
        .words(", "), .accented("a new version waits"),
      ])
    }
  }
}
