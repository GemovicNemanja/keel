import AppKit
import KeelDesignConfig
import SwiftUI

/// The keyboard's place in a menu, which the menu hands to the rows it holds: the row the arrow
/// keys are on, by its key.
public struct KeelMenuFocus<Key: Hashable> {
  let binding: FocusState<Key?>.Binding

  /// The row the keyboard is on; nil for none, as when the menu opens.
  public var key: Key? { binding.wrappedValue }
}

/// The menu opened from the menu bar icon (`spec/design/README.md` section 7.5): its head over a
/// rule, its sections, which scroll as one region when the menu is at its tallest, and its foot
/// rows under a rule, all at `width` and no taller than `tallest`, drawn as the menu panel's glass.
/// The arrow keys move the keyboard between the rows named in `rows`, in their order, and Return
/// presses the one it is on; the menu opens with no row focused, wherever the keyboard was when it
/// last closed. The menu decides nothing: a press is the app's.
public struct KeelMenu<Key: Hashable, Head: View, Sections: View, Foot: View>: View {
  let width: CGFloat
  let tallest: CGFloat?
  let rows: [Key]
  let showsSections: Bool
  let press: (Key) -> Void
  let panel: ((NSWindow) -> Void)?
  let head: Head
  let sections: (KeelMenuFocus<Key>) -> Sections
  let foot: (KeelMenuFocus<Key>) -> Foot
  @FocusState private var focused: Key?
  @Environment(\.keelTokens) private var tokens

  /// A menu `width` wide and no taller than `tallest` (nil for no bound;
  /// `KeelMenuBound.tallest(screens:bound:margin:)` gives the menu bar's), whose arrow keys move between `rows`, every row the
  /// keyboard reaches, top to bottom, and whose Return calls `press` with the focused row's key.
  /// `head` sits over a rule; `sections`, shown while `showsSections`, are one region between the
  /// head and `foot`, laid out whole while there is room and otherwise scrolling, so the head and
  /// the foot rows stay where they are, with a row the arrow keys reach scrolled into view. `panel`
  /// is handed the window the menu is drawn in each time the menu moves into one.
  public init(
    width: CGFloat, tallest: CGFloat?, rows: [Key], showsSections: Bool = true,
    press: @escaping (Key) -> Void, panel: ((NSWindow) -> Void)? = nil,
    @ViewBuilder head: () -> Head,
    @ViewBuilder sections: @escaping (KeelMenuFocus<Key>) -> Sections,
    @ViewBuilder foot: @escaping (KeelMenuFocus<Key>) -> Foot
  ) {
    self.width = width
    self.tallest = tallest
    self.rows = rows
    self.showsSections = showsSections
    self.press = press
    self.panel = panel
    self.head = head()
    self.sections = sections
    self.foot = foot
  }

  /// The head, the sections and the foot rows in the panel.
  public var body: some View {
    let focus = KeelMenuFocus(binding: $focused)
    KeelCanvasWidth(width: width, maxHeight: tallest) {
      MenuStack(tallest: tallest) {
        head.keelRule(.bottom)
        if showsSections {
          ScrollViewReader { scroller in
            KeelScrollingBody { VStack(alignment: .leading, spacing: 0) { sections(focus) } }
              .onChange(of: focused) { _, key in
                if let key { scroller.scrollTo(key) }
              }
          }
        }
        VStack(alignment: .leading, spacing: 0) { foot(focus) }
          .padding(tokens.space.s8)
          .keelRule(.top, shown: showsSections)
      }
    }
    .keelGlass(.menuPanel)
    .keelTooltipHost()
    .onKeyPress(.downArrow) { move(by: 1) }
    .onKeyPress(.upArrow) { move(by: -1) }
    .onKeyPress(.return) { pressFocused() }
    .background(MenuOpenings(ended: { focused = nil }, panel: panel))
  }

  func move(by step: Int) -> KeyPress.Result {
    guard let next = MenuKeys.next(in: rows, from: focused, by: step) else { return .ignored }
    focused = next
    return .handled
  }

  func pressFocused() -> KeyPress.Result {
    guard let focused, rows.contains(focused) else { return .ignored }
    press(focused)
    return .handled
  }
}

/// How tall the menu may be.
public enum KeelMenuBound {
  /// The tallest the menu may be: `bound`, and never more than the visible height of the lowest
  /// of `screens` (their `visibleFrame`s) less `margin` above and below, since the screen the
  /// menu bar opens the panel on is known only once it shows. With no screen, `bound`.
  public static func tallest(screens: [CGRect], bound: CGFloat, margin: CGFloat) -> CGFloat {
    screens.map { max(0, min(bound, $0.height - 2 * margin)) }.min() ?? bound
  }
}

/// The arrow keys' steps between a menu's rows.
enum MenuKeys {
  /// The row `step` rows on from `focused`, stopping at the first and the last; from no row, or
  /// one no longer in `keys`, the first going down and the last going up. Nil with no rows.
  static func next<Key: Equatable>(in keys: [Key], from focused: Key?, by step: Int) -> Key? {
    guard !keys.isEmpty else { return nil }
    let index = focused.flatMap { keys.firstIndex(of: $0) }
    let next =
      index.map { min(max($0 + step, 0), keys.count - 1) } ?? (step > 0 ? 0 : keys.count - 1)
    return keys[next]
  }
}

/// The menu's head, its sections and its foot rows, top to bottom, as tall as the three while
/// that is no taller than `tallest` and otherwise `tallest`, the sections alone giving way,
/// whatever height it is offered. The menu bar's panel keeps the size it was first laid out at
/// and grows only to the least its content needs; laid out as a stack, the sections' scroll view
/// would need no height, so rows that arrived after the panel was sized would get none. Measured
/// this way, the menu needs its whole height at any height offered, and the panel grows to it.
struct MenuStack: Layout {
  let tallest: CGFloat?

  /// Each part's height at `width`: the head's and the foot's their own, and the sections' their
  /// own while the menu, no taller than `tallest` or `room`, has it, and otherwise what is left
  /// between the two.
  func heights(width: CGFloat?, room: CGFloat?, subviews: Subviews) -> [CGFloat] {
    var heights = subviews.map {
      $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
    guard heights.count > 2, let head = heights.first, let foot = heights.last else {
      return heights
    }
    let bound = [tallest, room].compactMap { $0 }.min() ?? .infinity
    var left = max(0, bound - head - foot)
    for index in 1..<(heights.count - 1) {
      heights[index] = min(heights[index], left)
      left -= heights[index]
    }
    return heights
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    return CGSize(
      width: width, height: heights(width: width, room: nil, subviews: subviews).reduce(0, +))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var top = bounds.minY
    let heights = heights(width: bounds.width, room: bounds.height, subviews: subviews)
    for (subview, height) in zip(subviews, heights) {
      subview.place(
        at: CGPoint(x: bounds.minX, y: top), anchor: .topLeading,
        proposal: ProposedViewSize(width: bounds.width, height: height))
      top += height
    }
  }
}

/// Ends the keyboard's place in the menu each time its panel becomes key, as it opens, and
/// resigns it, as it closes, and hands the panel to the app. The menu bar's panel keeps its
/// content from one opening to the next, and with it the row a click or an arrow key focused,
/// which AppKit makes first responder again when the panel becomes key; without this the menu
/// would open with a row drawn focused long after it was pressed.
struct MenuOpenings: NSViewRepresentable {
  let ended: () -> Void
  let panel: ((NSWindow) -> Void)?

  func makeNSView(context: Context) -> MenuOpeningsView {
    MenuOpeningsView(ended: ended, panel: panel)
  }

  func updateNSView(_ view: MenuOpeningsView, context: Context) {
    view.ended = ended
    view.panel = panel
  }
}

/// The view that watches the panel it is in. `watched` is the panel, which the view takes when it
/// moves into one and lets go of when it leaves it, which removes its observers; a test sets it to
/// any object to post the panel's notifications with no window.
final class MenuOpeningsView: NSView {
  /// The panel's notifications that end the keyboard's place.
  static let names: [Notification.Name] = [
    NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
  ]

  var ended: () -> Void
  var panel: ((NSWindow) -> Void)?
  weak var watched: AnyObject? {
    didSet { if watched !== oldValue { observe() } }
  }
  private var observers: [NSObjectProtocol] = []

  init(ended: @escaping () -> Void, panel: ((NSWindow) -> Void)?) {
    self.ended = ended
    self.panel = panel
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    watched = window
    if let window { panel?(window) }
  }

  private func observe() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    guard let watched else { return }
    observers = Self.names.map { name in
      NotificationCenter.default.addObserver(forName: name, object: watched, queue: .main) {
        [weak self] _ in
        // On the next turn, after AppKit and SwiftUI have restored the panel's first
        // responder, so the focus they gave back is the one that ends.
        DispatchQueue.main.async { self?.ended() }
      }
    }
  }
}

/// A row of the menu: the whole row is the button, on the raised fill at the medium radius while
/// the keyboard is on it, and with `hovers` while the pointer is too. The fill moves between rows
/// at once, as a native menu's does.
public struct KeelMenuRow<Key: Hashable, Content: View>: View {
  let key: Key
  let focus: KeelMenuFocus<Key>
  let shortcut: KeyboardShortcut?
  let hovers: Bool
  let action: () -> Void
  let content: Content
  @State private var hovering = false
  @Environment(\.keelTokens) private var tokens

  /// The row `key` among the menu's rows, its place in `focus`, drawing `content` and calling
  /// `action` when clicked or pressed. Only a row given a `shortcut` answers one while the menu
  /// shows; `hovers` draws the fill under the pointer as well as under the keyboard.
  public init(
    _ key: Key, focus: KeelMenuFocus<Key>, shortcut: KeyboardShortcut? = nil,
    hovers: Bool = false, action: @escaping () -> Void, @ViewBuilder content: () -> Content
  ) {
    self.key = key
    self.focus = focus
    self.shortcut = shortcut
    self.hovers = hovers
    self.action = action
    self.content = content()
  }

  /// Whether the row draws its fill: the keyboard is on it, or, with `hovers`, the pointer.
  static func filled(focused: Bool, hovering: Bool, hovers: Bool) -> Bool {
    focused || (hovers && hovering)
  }

  /// The content across the row, the button.
  public var body: some View {
    let filled = Self.filled(focused: focus.key == key, hovering: hovering, hovers: hovers)
    Button(action: action) {
      content
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
    .buttonStyle(.wholeLabel)
    .keyboardShortcut(shortcut)
    .focusable()
    .focused(focus.binding, equals: key)
    .id(key)
    .background(
      RoundedRectangle(cornerRadius: tokens.radius.md)
        .fill(filled ? Color(tokens.color.raised) : .clear)
        .transaction { $0.animation = nil }
    )
    .onHover { hovering = $0 }
  }
}

/// A row of the menu with a button of its own at its end, such as a stop button, and the question
/// that button asks, when it asks one, under both: the question sits in place in the menu, its
/// rows unmoved above it. The app attaches the question's motion.
public struct KeelMenuRowGroup<Row: View, Trailing: View, Question: View>: View {
  let row: Row
  let trailing: Trailing
  let question: Question
  @Environment(\.keelTokens) private var tokens

  /// `row` with `trailing` at its end, and `question` under them.
  public init(
    @ViewBuilder row: () -> Row, @ViewBuilder trailing: () -> Trailing,
    @ViewBuilder question: () -> Question
  ) {
    self.row = row()
    self.trailing = trailing()
    self.question = question()
  }

  /// The row and its button on a line, the question under them.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s8) {
      HStack(alignment: .center, spacing: tokens.space.s10) {
        row
        trailing
      }
      question
    }
  }
}

extension KeelMenuRowGroup where Question == EmptyView {
  /// `row` with `trailing` at its end, asking nothing.
  public init(@ViewBuilder row: () -> Row, @ViewBuilder trailing: () -> Trailing) {
    self.init(row: row, trailing: trailing) { EmptyView() }
  }
}

/// The menu's head: the app's brand, heard as its title and a heading, with an accessory at its
/// end, such as a state's badge, and under them notes in the caption role in the muted ink. The
/// brand's line is never shorter than `minLine`, so the head keeps its height whether the
/// accessory shows or not.
public struct KeelMenuHead<Brand: View, Accessory: View>: View {
  let title: String
  let brand: Brand
  let accessory: Accessory
  let notes: [String]
  let minLine: CGFloat?
  @Environment(\.keelTokens) private var tokens

  /// A head showing `brand`, which a screen reader hears as `title`, with `accessory` at its end
  /// and `notes` under it, one sentence each; its first line is at least `minLine` tall, the
  /// accessory's height when it is a badge that comes and goes.
  public init(
    _ title: String, notes: [String] = [], minLine: CGFloat? = nil,
    @ViewBuilder brand: () -> Brand, @ViewBuilder accessory: () -> Accessory
  ) {
    self.title = title
    self.brand = brand()
    self.accessory = accessory()
    self.notes = notes
    self.minLine = minLine
  }

  /// The brand and the accessory on one line, the notes under them.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s6) {
      HStack(spacing: tokens.space.s8) {
        brand
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: title))
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        accessory
      }
      .frame(minHeight: minLine)
      ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
        Text(verbatim: note).keelType(.caption)
          .foregroundStyle(Color(tokens.color.muted))
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, tokens.space.s16)
    .padding(.vertical, tokens.space.s12)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension KeelMenuHead where Accessory == EmptyView {
  /// A head with no accessory.
  public init(
    _ title: String, notes: [String] = [], minLine: CGFloat? = nil,
    @ViewBuilder brand: () -> Brand
  ) {
    self.init(title, notes: notes, minLine: minLine, brand: brand) { EmptyView() }
  }
}

/// A section of the menu's body: its rows `space.2` apart and `space.8` in from its edges, under
/// a rule when `ruled`; the first section after the head leaves it off, since the head's own rule
/// stands for it.
public struct KeelMenuSection<Content: View>: View {
  let ruled: Bool
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A section of `content`, under a rule when `ruled`.
  public init(ruled: Bool, @ViewBuilder content: () -> Content) {
    self.ruled = ruled
    self.content = content()
  }

  /// The rows in their padding.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s2) { content }
      .padding(tokens.space.s8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .keelRule(.top, shown: ruled)
  }
}

/// A section's label in the menu: the words at medium weight in the section role, in the muted
/// ink, with figures of one width so a count keeps its place, `space.8` across, `space.4` above
/// and `space.6` below, heard as a heading.
public struct KeelMenuSectionLabel: View {
  let text: String
  @Environment(\.keelTokens) private var tokens

  /// A label reading `text`.
  public init(_ text: String) {
    self.text = text
  }

  /// The words.
  public var body: some View {
    Text(verbatim: text).keelType(.section, weight: .medium)
      .foregroundStyle(Color(tokens.color.muted))
      .monospacedDigit()
      .padding(.horizontal, tokens.space.s8)
      .padding(.top, tokens.space.s4)
      .padding(.bottom, tokens.space.s6)
      .accessibilityAddTraits(.isHeader)
  }
}

/// A foot row's content: its glyph in the muted ink, as tall as the label's line, before its
/// label in the body ink, and at its end its detail, such as a count, and its shortcut in the
/// caption role in the muted ink, the shortcut at the end of a column `space.24` wide, so the
/// shortcuts of rows under each other line up.
public struct KeelMenuFootRow: View {
  let label: String
  let glyph: GlyphSource?
  let detail: String?
  let shortcut: String?
  @Environment(\.keelTokens) private var tokens

  /// A row reading `label`, led by one of Keel's glyphs, with `detail` and `shortcut` at its end.
  public init(
    _ label: String, glyph: KeelGlyph? = nil, detail: String? = nil, shortcut: String? = nil
  ) {
    self.init(label, source: glyph.map(GlyphSource.keel), detail: detail, shortcut: shortcut)
  }

  /// A row reading `label`, led by an app's own drawing, with `detail` and `shortcut` at its end.
  public init(
    _ label: String, drawing: GlyphDrawing, detail: String? = nil, shortcut: String? = nil
  ) {
    self.init(label, source: .drawing(drawing), detail: detail, shortcut: shortcut)
  }

  init(_ label: String, source: GlyphSource?, detail: String?, shortcut: String?) {
    self.label = label
    self.glyph = source
    self.detail = detail
    self.shortcut = shortcut
  }

  /// The glyph, the label, the detail and the shortcut on one line.
  public var body: some View {
    let roles = tokens.color
    HStack(spacing: tokens.space.s10) {
      if let glyph { glyph.view(size: tokens.line(.body), color: Color(roles.muted)) }
      Text(verbatim: label).keelType(.body).foregroundStyle(Color(roles.body)).lineLimit(1)
      Spacer(minLength: 0)
      if let detail {
        Text(verbatim: detail).keelType(.caption).foregroundStyle(Color(roles.muted))
          .monospacedDigit().fixedSize()
      }
      if let shortcut {
        Text(verbatim: shortcut).keelType(.caption).foregroundStyle(Color(roles.muted))
          .fixedSize()
          .frame(minWidth: tokens.space.s24, alignment: .trailing)
      }
    }
    .padding(tokens.space.s8)
  }
}

/// A foot row that holds a control, such as the segmented switch that sets the appearance: its
/// glyph and label as a foot row's, and the control at its end, `space.4` above and below it, so
/// the row is as tall as the taller of the label's row and the control.
public struct KeelMenuControlRow<Control: View>: View {
  let label: String
  let glyph: GlyphSource?
  let control: Control
  @Environment(\.keelTokens) private var tokens

  /// A row reading `label`, led by `glyph`, with `control` at its end.
  public init(_ label: String, glyph: KeelGlyph? = nil, @ViewBuilder control: () -> Control) {
    self.label = label
    self.glyph = glyph.map(GlyphSource.keel)
    self.control = control()
  }

  /// The glyph, the label and the control on one line.
  public var body: some View {
    let roles = tokens.color
    HStack(spacing: tokens.space.s10) {
      if let glyph { glyph.view(size: tokens.line(.body), color: Color(roles.muted)) }
      Text(verbatim: label).keelType(.body).foregroundStyle(Color(roles.body)).lineLimit(1)
        .padding(.vertical, tokens.space.s8 - tokens.space.s4)
      Spacer(minLength: 0)
      control
    }
    .padding(.horizontal, tokens.space.s8)
    .padding(.vertical, tokens.space.s4)
  }
}

/// A menu row's tile: a glyph from the icon set's 20 point drawings on a fill at the medium
/// radius, `space.4` in from its edges.
public struct KeelMenuTile: View {
  let glyph: GlyphSource
  let fill: Color
  let ink: Color
  @Environment(\.keelTokens) private var tokens

  /// One of Keel's glyphs in `ink` on `fill`.
  public init(_ glyph: KeelGlyph, fill: Color, ink: Color) {
    self.glyph = .keel(glyph)
    self.fill = fill
    self.ink = ink
  }

  /// An app's own drawing in `ink` on `fill`.
  public init(drawing: GlyphDrawing, fill: Color, ink: Color) {
    self.glyph = .drawing(drawing)
    self.fill = fill
    self.ink = ink
  }

  /// The glyph on its fill.
  public var body: some View {
    glyph.view(size: 20, color: ink)
      .padding(tokens.space.s4)
      .background(RoundedRectangle(cornerRadius: tokens.radius.md).fill(fill))
      .accessibilityHidden(true)
  }
}

/// A menu row that leads somewhere: its tile, its title at medium weight in the ink with its
/// detail under it in the caption role, and a chevron in the muted ink at its end, pointing down
/// while what it leads to is open under it. A screen reader hears the row as one element.
public struct KeelMenuTileRow: View {
  let title: String
  let detail: String?
  let tile: KeelMenuTile
  let open: Bool?
  @Environment(\.keelTokens) private var tokens

  /// A row titled `title` with `detail` under it, led by `tile`; `open` nil draws no chevron,
  /// false one pointing right, true one pointing down.
  public init(_ title: String, detail: String? = nil, tile: KeelMenuTile, open: Bool? = false) {
    self.title = title
    self.detail = detail
    self.tile = tile
    self.open = open
  }

  /// The tile, the words and the chevron.
  public var body: some View {
    let roles = tokens.color
    HStack(spacing: tokens.space.s12) {
      tile
      VStack(alignment: .leading, spacing: 0) {
        Text(verbatim: title).keelType(.body, weight: .medium)
          .foregroundStyle(Color(roles.ink)).lineLimit(1).truncationMode(.middle)
        if let detail {
          Text(verbatim: detail).keelType(.caption).foregroundStyle(Color(roles.muted))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 0)
      if let open {
        GlyphView(
          open ? .chevronDown : .chevronRight, size: tokens.line(.body),
          color: Color(roles.muted))
      }
    }
    .padding(tokens.space.s8)
    .accessibilityElement(children: .combine)
  }
}

/// Where a glyph comes from: Keel's set, drawn at the drawing for its size, or an app's own.
enum GlyphSource {
  case keel(KeelGlyph)
  case drawing(GlyphDrawing)

  @MainActor func view(size: Double, color: Color) -> GlyphView {
    switch self {
    case .keel(let glyph): return GlyphView(glyph, size: size, color: color)
    case .drawing(let drawing): return GlyphView(drawing, size: size, color: color)
    }
  }
}
