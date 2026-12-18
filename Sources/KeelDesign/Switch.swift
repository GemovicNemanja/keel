import KeelDesignConfig
import SwiftUI

/// The colours of a segmented switch: its track and its selected segment, each with a border and,
/// in glass, a top light; the selected segment's shadow in glass.
struct SwitchLook: Equatable {
  let track: DesignColor
  let trackBorder: DesignColor
  let trackLight: DesignColor?
  let selected: DesignColor
  let selectedBorder: DesignColor
  let selectedLight: DesignColor?
  let selectedShadow: DesignShadow?

  /// The menu's switch in glass or solid (`glass.menu-switch.*`), or a window's switch from the
  /// colour roles, always solid.
  init(_ tokens: DesignTokens, drawing: GlassDrawing, inMenuPanel: Bool) {
    let glass = tokens.glass.menuSwitch
    let roles = tokens.color
    switch (inMenuPanel, drawing) {
    case (false, _):
      (track, trackBorder, selected, selectedBorder) = (
        roles.inset, roles.edge, roles.surface, roles.edge
      )
      (trackLight, selectedLight, selectedShadow) = (nil, nil, nil)
    case (true, .solid):
      let solid = glass.solid
      (track, trackBorder, selected, selectedBorder) = (
        solid.track, solid.trackBorder, solid.selected, solid.selectedBorder
      )
      (trackLight, selectedLight, selectedShadow) = (nil, nil, nil)
    case (true, .glass):
      (track, trackBorder, selected, selectedBorder) = (
        glass.track, glass.trackBorder, glass.selected, glass.selectedBorder
      )
      (trackLight, selectedLight, selectedShadow) = (
        glass.trackHighlight, glass.selectedHighlight, glass.selectedShadow
      )
    }
  }
}

/// A segmented switch: one choice of a few, each a word, on a capsule track. In windows it is
/// solid in the colour roles; inside `keelGlass(.menuPanel)` it is the menu's switch, glass or
/// solid by the glass rule (`spec/design/README.md` section 7.4). Each segment is a button a
/// screen reader names by its word and marks when selected, inside the switch's own label.
public struct KeelSegmentedSwitch<Value: Hashable>: View {
  let label: String
  let options: [Value]
  @Binding var selection: Value
  let title: (Value) -> String
  @Environment(\.keelInMenuPanel) private var inMenuPanel

  /// A switch named `label` for a screen reader, choosing `selection` among `options`, each shown
  /// as its `title`.
  public init(
    _ label: String, selection: Binding<Value>, options: [Value],
    title: @escaping (Value) -> String
  ) {
    self.label = label
    self._selection = selection
    self.options = options
    self.title = title
  }

  /// The track with a segment for each option.
  public var body: some View {
    GlassReader(surface: .menuSwitch) { rule, tokens in
      // Only the menu's switch follows the glass rule; a window's is always solid.
      let drawing = inMenuPanel ? rule : .solid
      let look = SwitchLook(tokens, drawing: drawing, inMenuPanel: inMenuPanel)
      let edge = GlassEdges(shape: Capsule(), border: look.trackBorder, light: look.trackLight)
      HStack(spacing: tokens.space.s2) {
        ForEach(options, id: \.self) { option in
          segment(option, look: look, tokens: tokens)
        }
      }
      .padding(tokens.space.s2 + 1)
      .background { GlassGround(drawing: drawing, tint: look.track, shape: Capsule()) }
      .overlay { edge }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(label)
    }
  }

  private func segment(_ option: Value, look: SwitchLook, tokens: DesignTokens) -> some View {
    let selected = option == selection
    return Button {
      selection = option
    } label: {
      Text(verbatim: title(option))
        .keelType(.caption, weight: selected ? .medium : .regular)
        .foregroundStyle(Color(selected ? tokens.color.ink : tokens.color.body))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, tokens.space.s10)
        .padding(.vertical, tokens.space.s2)
        .background {
          if selected {
            Capsule().fill(Color(look.selected))
              .overlay {
                GlassEdges(
                  shape: Capsule(), border: look.selectedBorder, light: look.selectedLight)
              }
              .background {
                if let shadow = look.selectedShadow {
                  OuterShadow(shadow: shadow, shape: Capsule())
                }
              }
          }
        }
    }
    .buttonStyle(.wholeLabel)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
