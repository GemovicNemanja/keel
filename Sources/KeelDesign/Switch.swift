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

/// The coordinate space a switch's segments are measured in.
private let switchTrackSpace = "keel-switch-track"

/// A segmented switch: one choice of a few, each a word, on a capsule track. In windows it is
/// solid in the colour roles; inside `keelGlass(.menuPanel)` it is the menu's switch, glass or
/// solid by the glass rule (`spec/design/README.md` section 7.4). Each segment is a button a
/// screen reader names by its word and marks when selected, inside the switch's own label.
///
/// The selected segment is one thumb under the words, which travels to the chosen segment on two
/// springs, one for each edge (section 7.5), so it stretches toward where it goes and settles as
/// its back edge catches up; under Reduce Motion it fades out where it was and in where it lands.
/// Every segment holds the width of its selected face, so the words stay still under the thumb,
/// and each word's ink and weight crossfade.
public struct KeelSegmentedSwitch<Value: Hashable>: View {
  let label: String
  let options: [Value]
  @Binding var selection: Value
  let title: (Value) -> String
  /// The thumb's edges, which follow the chosen segment's measured frame.
  @StateObject private var springs: EdgeSprings
  /// Each segment's frame in the track, by its place.
  @State private var frames: [Int: CGRect] = [:]
  @Environment(\.keelInMenuPanel) private var inMenuPanel

  /// A switch named `label` for a screen reader, choosing `selection` among `options`, each shown
  /// as its `title`.
  public init(
    _ label: String, selection: Binding<Value>, options: [Value],
    title: @escaping (Value) -> String
  ) {
    self.init(label, selection: selection, options: options, title: title, springs: nil)
  }

  init(
    _ label: String, selection: Binding<Value>, options: [Value],
    title: @escaping (Value) -> String, springs: EdgeSprings?
  ) {
    self.label = label
    self._selection = selection
    self.options = options
    self.title = title
    _springs = StateObject(wrappedValue: springs ?? EdgeSprings())
  }

  /// Where the thumb is to be: the segments' frames and the chosen one.
  struct Placement: Equatable {
    let frames: [Int: CGRect]
    let chosen: Int?
  }

  /// The track with a segment for each option.
  public var body: some View {
    GlassReader(surface: .menuSwitch) { rule, _, tokens in
      MotionReader { motionLook, motion in
        // Only the menu's switch follows the glass rule; a window's is always solid.
        let drawing = inMenuPanel ? rule : .solid
        let look = SwitchLook(tokens, drawing: drawing, inMenuPanel: inMenuPanel)
        let chosen = options.firstIndex(of: selection)
        // The one thumb draws the selected segment once it is placed, unless Reduce Motion fades
        // each segment's own.
        let travels = !motionLook.reduceMotion && springs.edges != nil
        HStack(spacing: tokens.space.s2) {
          ForEach(Array(options.enumerated()), id: \.offset) { index, option in
            segment(option, look: look, tokens: tokens, ownThumb: !travels)
              .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(switchTrackSpace))
              } action: {
                frames[index] = $0
              }
          }
        }
        .background(alignment: .topLeading) {
          if travels, let chosen, let frame = frames[chosen] {
            SwitchThumb(springs: springs, top: frame.minY, height: frame.height, look: look)
          }
        }
        .coordinateSpace(.named(switchTrackSpace))
        .onChange(of: Placement(frames: frames, chosen: chosen), initial: true) { _, placement in
          guard let chosen = placement.chosen, let frame = placement.frames[chosen] else { return }
          springs.follow(
            EdgeSprings.Edges(leading: frame.minX, trailing: frame.maxX), chosen: chosen,
            reduceMotion: motionLook.reduceMotion, motion)
        }
        .padding(tokens.space.s2 + 1)
        .background { GlassGround(drawing: drawing, tint: look.track, shape: Capsule()) }
        .overlay {
          GlassEdges(shape: Capsule(), border: look.trackBorder, light: look.trackLight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
      }
    }
  }

  /// One segment: its word in the selected face, at caption medium in the ink, over the other
  /// face, at caption in the body role, the one shown crossfading on `state`, so the segment is
  /// as wide selected as not. With `ownThumb` it draws the selected pill itself, fading on
  /// `select`, as it does under Reduce Motion and before the thumb is placed.
  func segment(_ option: Value, look: SwitchLook, tokens: DesignTokens, ownThumb: Bool)
    -> some View
  {
    let selected = option == selection
    let word = title(option)
    return Button {
      selection = option
    } label: {
      ZStack {
        Text(verbatim: word)
          .keelType(.caption, weight: .medium)
          .foregroundStyle(Color(tokens.color.ink))
          .keelShown(selected)
        Text(verbatim: word)
          .keelType(.caption, weight: .regular)
          .foregroundStyle(Color(tokens.color.body))
          .keelShown(!selected)
      }
      .lineLimit(1)
      .fixedSize()
      .padding(.horizontal, tokens.space.s10)
      .padding(.vertical, tokens.space.s2)
      .background {
        if ownThumb {
          SwitchPill(look: look).keelShown(selected, .select)
        }
      }
      .contentShape(Capsule())
    }
    .buttonStyle(.wholeLabel)
    .accessibilityLabel(word)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// The selected segment's pill filling its frame: its fill, border and top light, and its shadow.
struct SwitchPill: View {
  let look: SwitchLook

  var body: some View {
    Capsule().fill(Color(look.selected))
      .overlay {
        GlassEdges(shape: Capsule(), border: look.selectedBorder, light: look.selectedLight)
      }
      .background {
        if let shadow = look.selectedShadow {
          OuterShadow(shadow: shadow, shape: Capsule())
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// The switch's one thumb: the selected pill between its two edges as they are now, drawn at its
/// true width each frame, so its corners, border, light and shadow stay exact while it stretches.
struct SwitchThumb: View {
  @ObservedObject var springs: EdgeSprings
  let top: CGFloat
  let height: CGFloat
  let look: SwitchLook

  var body: some View {
    if let edges = springs.edges {
      SwitchPill(look: look)
        .frame(width: max(edges.width, 0), height: height)
        .offset(x: edges.leading, y: top)
    }
  }
}
