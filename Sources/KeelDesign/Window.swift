import KeelDesignConfig
import SwiftUI

/// A hairline in a colour role on one side of a view, outside it, so the view grows by the line.
struct Rule: ViewModifier {
  let edge: Edge
  var color: KeyPath<ColorRoles, DesignColor> = \.edge
  var shown = true
  @Environment(\.keelTokens) private var tokens

  func body(content: Content) -> some View {
    let line = Rectangle().fill(Color(tokens.color[keyPath: color]))
    let alignment: Alignment
    switch edge {
    case .top: alignment = .top
    case .bottom: alignment = .bottom
    case .leading: alignment = .leading
    case .trailing: alignment = .trailing
    }
    let across = edge == .top || edge == .bottom
    return content.padding(Edge.Set(edge), shown ? 1 : 0).overlay(alignment: alignment) {
      if shown { line.frame(width: across ? nil : 1, height: across ? 1 : nil) }
    }
  }
}

extension View {
  /// A 1 point hairline on one side of this view, outside it, so the view grows by the line: in
  /// the edge role, or the colour role `color` names; none while `shown` is false, as for the rule
  /// over a menu's first section, which the head's own rule stands for.
  public func keelRule(
    _ edge: Edge, color: KeyPath<ColorRoles, DesignColor> = \.edge, shown: Bool = true
  ) -> some View {
    modifier(Rule(edge: edge, color: color, shown: shown))
  }
}

/// A window's title bar: the title at medium weight in the ink, centred between a leading and a
/// trailing slot, on the surface over a rule. A real window leaves room for its controls in the
/// leading slot. Always solid.
public struct KeelTitleBar<Leading: View, Trailing: View>: View {
  let title: String
  let leading: Leading
  let trailing: Trailing
  @Environment(\.keelTokens) private var tokens

  /// A bar titled `title`, with `leading` and `trailing` at its ends.
  public init(
    _ title: String, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
  ) {
    self.title = title
    self.leading = leading()
    self.trailing = trailing()
  }

  /// The slots and the title.
  public var body: some View {
    // Each slot is wrapped, so an empty one is still a subview of the line.
    CentredLine(spacing: tokens.space.s12) {
      HStack(spacing: 0) { leading }
      Text(verbatim: title).keelType(.body, weight: .medium)
        .foregroundStyle(Color(tokens.color.ink)).lineLimit(1)
        .accessibilityAddTraits(.isHeader)
      HStack(spacing: 0) { trailing }
    }
    .padding(.horizontal, tokens.space.s16)
    .padding(.vertical, tokens.space.s12)
    .background(Color(tokens.color.surface))
    .keelRule(.bottom)
  }
}

extension KeelTitleBar where Leading == EmptyView, Trailing == EmptyView {
  /// A bar with its title alone.
  public init(_ title: String) {
    self.init(title, leading: { EmptyView() }, trailing: { EmptyView() })
  }
}

/// Three subviews on a line: the first at its start, the last at its end, and the middle one at
/// its centre, cut short to keep `spacing` clear of the wider end.
struct CentredLine: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let side = max(sizes.first?.width ?? 0, sizes.last?.width ?? 0)
    let middle = sizes.count == 3 ? sizes[1].width : 0
    return CGSize(
      width: proposal.width ?? 2 * (side + spacing) + middle,
      height: sizes.map(\.height).max() ?? 0)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    guard subviews.count == 3 else { return }
    let side = max(
      subviews[0].sizeThatFits(.unspecified).width, subviews[2].sizeThatFits(.unspecified).width)
    subviews[0].place(
      at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
    subviews[2].place(
      at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    subviews[1].place(
      at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
      proposal: ProposedViewSize(width: max(0, bounds.width - 2 * (side + spacing)), height: nil))
  }
}

/// A window's footer: leading content, such as a sentence or a footer link, and its buttons at its
/// end, on the surface under a rule. Always solid.
public struct KeelFooter<Leading: View, Trailing: View>: View {
  let leading: Leading
  let trailing: Trailing
  @Environment(\.keelTokens) private var tokens

  /// A footer with `leading` at its start and `trailing`, its buttons, at its end.
  public init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
    self.leading = leading()
    self.trailing = trailing()
  }

  /// The leading content and the buttons.
  public var body: some View {
    HStack(spacing: tokens.space.s16) {
      leading
      Spacer(minLength: 0)
      HStack(spacing: tokens.space.s8) { trailing }
    }
    .padding(.horizontal, tokens.space.s24)
    .padding(.vertical, tokens.space.s16)
    .background(Color(tokens.color.surface))
    .keelRule(.top)
  }
}

/// A window's sidebar: its rows in a column on the surface, beside a rule at its trailing edge.
/// The app sets its width.
public struct KeelSidebar<Content: View>: View {
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A sidebar of `content`.
  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  /// The rows from the top.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s2) { content }
      .padding(tokens.space.s8)
      .frame(maxHeight: .infinity, alignment: .top)
      .background(Color(tokens.color.surface))
      .keelRule(.trailing)
  }
}

/// A pane: content on the surface inside a 1 point edge at the large radius.
public struct KeelPanel<Content: View>: View {
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A pane holding `content`.
  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  /// The content in its frame.
  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.lg)
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(tokens.color.surface))
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
  }
}

/// A sheet: its title in the title role, its content under it on the canvas, and its footer with
/// its buttons. Always solid.
public struct KeelSheet<Content: View, Buttons: View>: View {
  let title: String
  let content: Content
  let buttons: Buttons
  @Environment(\.keelTokens) private var tokens

  /// A sheet titled `title` holding `content`, with `buttons` in its footer.
  public init(
    _ title: String, @ViewBuilder content: () -> Content, @ViewBuilder buttons: () -> Buttons
  ) {
    self.title = title
    self.content = content()
    self.buttons = buttons()
  }

  /// The title, the content and the footer.
  public var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: tokens.space.s16) {
        Text(verbatim: title).keelType(.title, weight: .semibold)
          .foregroundStyle(Color(tokens.color.ink))
          .accessibilityAddTraits(.isHeader)
        content
      }
      .padding(tokens.space.s24)
      .frame(maxWidth: .infinity, alignment: .leading)
      KeelFooter(leading: { EmptyView() }, trailing: { buttons })
    }
    .background(Color(tokens.color.canvas))
  }
}

/// A window's body between its title bar and its footer, from its top-leading corner: laid out
/// whole while there is room, and otherwise the one thing that scrolls, so the bars stay in view.
public struct KeelScrollingBody<Content: View>: View {
  let content: () -> Content

  /// A body of `content`.
  public init(@ViewBuilder content: @escaping () -> Content) {
    self.content = content
  }

  /// The content whole, or in a scroll view.
  public var body: some View {
    ViewThatFits(in: .vertical) {
      WholePoints { content() }
      ScrollView(.vertical) { content() }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// Lays a surface out at its canvas width: its content is offered exactly `width` and sits at the
/// top-leading corner, as tall as it is at that width; with `maxHeight`, no taller than that, so a
/// window sized to its content stops there and its scrolling body gives way. Content wider than
/// `width` keeps its own width rather than being cut at both edges.
public struct KeelCanvasWidth: Layout {
  /// The width the content is offered.
  public var width: CGFloat
  /// The tallest the content is offered; nil for no bound.
  public var maxHeight: CGFloat?

  /// A layout `width` wide, no taller than `maxHeight`.
  public init(width: CGFloat, maxHeight: CGFloat? = nil) {
    self.width = width
    self.maxHeight = maxHeight
  }

  func offered(_ height: CGFloat?) -> CGFloat? {
    guard let maxHeight, let height else { return height }
    return min(height, maxHeight)
  }

  /// The canvas width, or the content's when wider, and the content's height at that width.
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    -> CGSize
  {
    let measure = { (height: CGFloat?) in
      subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: height)) }
    }
    var sizes = measure(offered(proposal.height))
    if proposal.height == nil, let maxHeight, (sizes.map(\.height).max() ?? 0) > maxHeight {
      sizes = measure(maxHeight)
    }
    return CGSize(
      width: max(width, sizes.map(\.width).max() ?? 0), height: sizes.map(\.height).max() ?? 0)
  }

  /// Places the content at the top-leading corner, offered the bounds' width and its height.
  public func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for subview in subviews {
      subview.place(
        at: bounds.origin, anchor: .topLeading,
        proposal: ProposedViewSize(width: bounds.width, height: offered(bounds.height)))
    }
  }
}

extension EnvironmentValues {
  /// The tallest a surface laid out by `keelCanvas(width:)` grows: the window follower's bound for
  /// each window it hosts, a menu panel's own bound for the menu, and nil, no bound, where a long
  /// surface is drawn whole, as offscreen snapshots draw it.
  @Entry public var keelTallest: CGFloat? = nil
}

extension View {
  /// Lays this surface out at its canvas width, whatever it holds, and no taller than its
  /// environment's `keelTallest` (`KeelCanvasWidth`). Every window and menu lays out through it,
  /// so none grows past its bound and its scrolling body gives way instead.
  public func keelCanvas(width: CGFloat) -> some View {
    modifier(KeelCanvas(width: width))
  }
}

/// A surface at its canvas width and no taller than its environment's bound.
private struct KeelCanvas: ViewModifier {
  let width: CGFloat
  @Environment(\.keelTallest) private var tallest

  func body(content: Content) -> some View {
    KeelCanvasWidth(width: width, maxHeight: tallest) { content }
  }
}
