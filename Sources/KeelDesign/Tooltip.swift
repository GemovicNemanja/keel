import KeelDesignConfig
import SwiftUI

/// Where a tooltip goes inside its window. The window's root draws the card over everything it
/// shows, wholly inside the window: above the control and centred on it where there is room,
/// moved left or right as little as that takes, below it where there is no room above, and
/// wrapped only when its words are wider than the window less its margins. A system tooltip opens
/// where the pointer is and can run past the window's edge, which is why a window draws its own.
struct TooltipPlacement {
  /// The room kept between the card and the window's edges.
  let margin: CGFloat
  /// The room between the card and its control.
  let gap: CGFloat

  /// The placement the design's space steps give: `space.8` from the edges and `space.4` from the
  /// control.
  init(_ tokens: DesignTokens) {
    margin = tokens.space.s8
    gap = tokens.space.s4
  }

  init(margin: CGFloat, gap: CGFloat) {
    self.margin = margin
    self.gap = gap
  }

  /// The widest a card may be in a window `bounds` wide.
  func widest(in bounds: CGSize) -> CGFloat {
    max(0, bounds.width - 2 * margin)
  }

  /// The top-left corner of a card of `size` for a control at `anchor`, both in the window's own
  /// coordinates with a top-left origin. A card taller than the window starts at its margin.
  func origin(anchor: CGRect, size: CGSize, bounds: CGSize) -> CGPoint {
    let above = anchor.minY - gap - size.height
    let below = anchor.maxY + gap
    var y = above >= margin ? above : below
    y = min(y, bounds.height - margin - size.height)
    y = max(y, margin)
    var x = anchor.midX - size.width / 2
    x = min(x, bounds.width - margin - size.width)
    x = max(x, margin)
    return CGPoint(x: x.rounded(), y: y.rounded())
  }
}

/// The tooltip a hovered control asks its window to show: its words and where the control is.
struct TooltipRequest: Equatable {
  let text: String
  let anchor: Anchor<CGRect>
}

/// The tooltip shown in a window, the last one a control asked for.
struct TooltipKey: PreferenceKey {
  static let defaultValue: TooltipRequest? = nil

  static func reduce(value: inout TooltipRequest?, nextValue: () -> TooltipRequest?) {
    if let next = nextValue() { value = next }
  }
}

/// A control's help: after the pointer rests on it a moment, its window shows the words in the
/// tooltip card.
struct TooltipModifier: ViewModifier {
  let text: String?
  /// How long the pointer rests before the card shows, as a system tooltip waits.
  static let delay: Duration = .milliseconds(700)

  @State private var shown = false
  @State private var waiting: Task<Void, Never>?

  func body(content: Content) -> some View {
    content
      .onHover { inside in
        waiting?.cancel()
        waiting = nil
        guard inside, let text, !text.isEmpty else {
          shown = false
          return
        }
        waiting = Task { @MainActor in
          try? await Task.sleep(for: Self.delay)
          if !Task.isCancelled { shown = true }
        }
      }
      .onDisappear {
        waiting?.cancel()
        shown = false
      }
      .anchorPreference(key: TooltipKey.self, value: .bounds) { anchor in
        guard shown, let text, !text.isEmpty else { return nil }
        return TooltipRequest(text: text, anchor: anchor)
      }
  }
}

/// Lays out the one card over a window: at its own width up to the window's less its margins,
/// where the placement puts it.
struct TooltipLayout: Layout {
  let anchor: CGRect
  let placement: TooltipPlacement

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    proposal.replacingUnspecifiedDimensions()
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    guard let card = subviews.first else { return }
    let widest = placement.widest(in: bounds.size)
    let ideal = card.sizeThatFits(.unspecified)
    let size =
      ideal.width <= widest
      ? ideal : card.sizeThatFits(ProposedViewSize(width: widest, height: nil))
    let origin = placement.origin(anchor: anchor, size: size, bounds: bounds.size)
    card.place(
      at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), anchor: .topLeading,
      proposal: ProposedViewSize(size))
  }
}

/// The tooltip card: caption text in the ink on the surface, inside a 1 point edge at the medium
/// radius, padded by the space steps 8 across and 4 down, over `shadow.tooltip`.
struct TooltipCard: View {
  let text: String
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    Text(verbatim: text)
      .keelType(.caption)
      .foregroundStyle(Color(tokens.color.ink))
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, tokens.space.s8)
      .padding(.vertical, tokens.space.s4)
      .background(shape.fill(Color(tokens.color.surface)))
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
      .background(OuterShadow(shadow: tokens.shadow.tooltip, shape: shape))
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// Draws the card a control of the window asks for over the window's content.
struct TooltipHost: ViewModifier {
  @Environment(\.keelTokens) private var tokens

  func body(content: Content) -> some View {
    content.overlayPreferenceValue(TooltipKey.self) { request in
      // The card fades in and out, a little quicker out, and never moves: another control's help
      // is a card of its own.
      ZStack {
        if let request {
          GeometryReader { proxy in
            TooltipLayout(anchor: proxy[request.anchor], placement: TooltipPlacement(tokens)) {
              TooltipCard(text: request.text)
            }
          }
          .allowsHitTesting(false)
          .id(request.text)
          .transition(KeelMotion.tooltipTransition(tokens.motion))
        }
      }
      .animation(KeelMotion.tooltip(shown: request != nil, tokens.motion), value: request?.text)
    }
  }
}

extension View {
  /// The control's help, shown in its window's tooltip card after the pointer rests on it; empty
  /// or nil words show nothing. A screen reader hears the control's own label and hint, not this.
  /// The window's root needs `keelTooltipHost()`.
  public func keelTooltip(_ text: String?) -> some View {
    modifier(TooltipModifier(text: text))
  }

  /// Makes this view, a window's root, draw the tooltips its controls ask for, inside its bounds.
  public func keelTooltipHost() -> some View {
    modifier(TooltipHost())
  }
}
