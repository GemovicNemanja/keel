import KeelDesignConfig
import SwiftUI

extension View {
  /// A hairline on one side of this view, outside it, so the view grows by the line: in the edge
  /// role, or the colour role `color` names.
  public func keelRule(_ edge: Edge, color: KeyPath<ColorRoles, DesignColor> = \.edge)
    -> some View
  {
    modifier(Rule(edge: edge, color: color))
  }
}

/// A pane for code and output lines: content on the inset fill inside a 1 point edge at the large
/// radius.
public struct KeelInsetPanel<Content: View>: View {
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
      .background(Color(tokens.color.inset))
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
  }
}

/// A table: a pane with a hairline in the edge role under every row but the last, which sits
/// beside the pane's own edge. Each row is keyed by the app's identity for it, so a row that joins
/// or leaves moves alone.
public struct KeelTable<Item, ID: Hashable, Row: View>: View {
  let items: [Item]
  let id: KeyPath<Item, ID>
  let row: (Item) -> Row
  @Environment(\.keelTokens) private var tokens

  /// A table of `items`, each keyed by `id` and drawn by `row`.
  public init(_ items: [Item], id: KeyPath<Item, ID>, @ViewBuilder row: @escaping (Item) -> Row) {
    self.items = items
    self.id = id
    self.row = row
  }

  /// The rows in a pane.
  public var body: some View {
    let last = items.last.map { $0[keyPath: id] }
    KeelPanel {
      VStack(spacing: 0) {
        ForEach(items, id: id) { item in
          if item[keyPath: id] == last {
            row(item)
          } else {
            row(item).keelRule(.bottom)
          }
        }
      }
    }
  }
}

/// A table's header bar or the label of a group of its rows: words at medium weight in the caption
/// role, in the body role, `space.20` across and `space.10` down on the raised fill, over a rule
/// inside the bar. The app puts its columns in the content.
public struct KeelTableHeader<Content: View>: View {
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A bar showing `content`.
  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  /// The content on the bar.
  public var body: some View {
    HStack(spacing: tokens.space.s12) { content }
      .keelType(.caption, weight: .medium)
      .foregroundStyle(Color(tokens.color.body))
      .padding(.horizontal, tokens.space.s20)
      .padding(.vertical, tokens.space.s10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(tokens.color.raised))
      .keelRule(.bottom)
  }
}

/// What a grant can and cannot do, a result's checks, or any list of lines that each passed or
/// did not: each line led by a check in the ok role or a cross in the muted role, its words in the
/// body role, the lines `space.12` apart. A screen reader hears each line as one element; the app's
/// words say which way it went, since a mark alone carries no meaning.
public struct KeelCheckList: View {
  /// One line.
  public struct Item: Sendable, Hashable {
    /// The words.
    public let text: String
    /// Whether the line passed: a check, or else a cross.
    public let passed: Bool

    /// A line reading `text`, marked by whether it `passed`.
    public init(_ text: String, passed: Bool) {
      self.text = text
      self.passed = passed
    }
  }

  let items: [Item]
  @Environment(\.keelTokens) private var tokens

  /// The list of `items`, in order.
  public init(_ items: [Item]) {
    self.items = items
  }

  /// The lines.
  public var body: some View {
    let roles = tokens.color
    VStack(alignment: .leading, spacing: tokens.space.s12) {
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        HStack(alignment: .top, spacing: tokens.space.s10) {
          GlyphView(
            item.passed ? .check : .close, size: 16,
            color: Color(item.passed ? roles.ok : roles.muted))
          Text(verbatim: item.text).keelType(.body).foregroundStyle(Color(roles.body))
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// Where a question in place is asked, which sets its frame and its measures.
public enum KeelQuestionPlace: String, CaseIterable, Sendable {
  /// In a window's body: inside the danger border at the large radius, `space.16` in with the
  /// hairline, its words `space.4` apart and its buttons `space.12` under them.
  case panel
  /// Under a row of a menu: inside the danger border at the medium radius, `space.12` across and
  /// `space.10` down with the hairline, its words `space.2` apart and its buttons `space.10`
  /// under them.
  case menu
  /// Across a table under a row: over a danger rule, `space.20` across and `space.12` down, its
  /// words `space.4` apart and its buttons `space.12` under them.
  case table
  /// Across a window above its footer: under a danger rule, `space.24` across and `space.12`
  /// down, its words `space.4` apart and its buttons `space.12` under them.
  case window
}

/// A question asked in place before something is deleted or stopped: its title at medium weight in
/// the body role in the ink over its sentence in the caption role in the body role, then the app's
/// buttons at its end, on the danger fill's background. A screen reader hears the title as a
/// heading.
public struct KeelQuestionInPlace<Buttons: View>: View {
  let title: String
  let message: String
  let place: KeelQuestionPlace
  let buttons: Buttons
  @Environment(\.keelTokens) private var tokens

  /// A question titled `title`, saying `message`, asked in `place`, with `buttons`, the app's
  /// small Cancel and its decision, at its end.
  public init(
    _ title: String, message: String, place: KeelQuestionPlace = .panel,
    @ViewBuilder buttons: () -> Buttons
  ) {
    self.title = title
    self.message = message
    self.place = place
    self.buttons = buttons()
  }

  /// The space steps of `place`: across, down, between the words, above the buttons.
  nonisolated static func measure(_ place: KeelQuestionPlace, _ space: SpaceScale) -> (
    across: Double, down: Double, words: Double, buttons: Double
  ) {
    switch place {
    case .panel: return (space.s16 + 1, space.s16 + 1, space.s4, space.s12)
    case .menu: return (space.s12 + 1, space.s10 + 1, space.s2, space.s10)
    case .table: return (space.s20, space.s12, space.s4, space.s12)
    case .window: return (space.s24, space.s12, space.s4, space.s12)
    }
  }

  /// The words and the buttons in their frame.
  public var body: some View {
    let roles = tokens.color
    let measure = Self.measure(place, tokens.space)
    let content = VStack(alignment: .leading, spacing: measure.buttons) {
      VStack(alignment: .leading, spacing: measure.words) {
        Text(verbatim: title).keelType(.body, weight: .medium).foregroundStyle(Color(roles.ink))
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Text(verbatim: message).keelType(.caption).foregroundStyle(Color(roles.body))
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: tokens.space.s8) {
        Spacer(minLength: 0)
        buttons
      }
    }
    .padding(.horizontal, measure.across)
    .padding(.vertical, measure.down)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(roles.dangerBg))
    Group {
      switch place {
      case .panel, .menu:
        let shape = RoundedRectangle(
          cornerRadius: place == .panel ? tokens.radius.lg : tokens.radius.md)
        content.clipShape(shape)
          .overlay(shape.strokeBorder(Color(roles.dangerBorder), lineWidth: 1))
      case .table: content.keelRule(.bottom, color: \.dangerBorder)
      case .window: content.keelRule(.top, color: \.dangerBorder)
      }
    }
    .accessibilityElement(children: .contain)
  }
}

/// Lays its subviews out in rows, as many to a row as fit, `spacing` apart across and down; a
/// subview wider than the row is offered the row's width, so it wraps inside it rather than
/// running past its end.
public struct KeelFlowLayout: Layout {
  /// The space between subviews and between rows, the app's choice of a space step.
  public var spacing: CGFloat

  /// A layout with `spacing` points between subviews and rows.
  public init(spacing: CGFloat) {
    self.spacing = spacing
  }

  struct Row: Equatable {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  /// The rows that subviews of `sizes` fill on a row `width` wide.
  func rows(_ sizes: [CGSize], width: CGFloat) -> [Row] {
    var rows: [Row] = []
    var row = Row()
    for (index, size) in sizes.enumerated() {
      if !row.indices.isEmpty, row.width + spacing + size.width > width {
        rows.append(row)
        row = Row()
      }
      row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
      row.height = max(row.height, size.height)
      row.indices.append(index)
    }
    if !row.indices.isEmpty { rows.append(row) }
    return rows
  }

  /// A subview's size on a row `width` wide: its own, or the row's width when it is wider.
  private func size(_ subview: LayoutSubview, width: CGFloat) -> CGSize {
    let size = subview.sizeThatFits(.unspecified)
    guard width.isFinite, size.width > width else { return size }
    return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
  }

  /// The proposed width, or the widest row's with none, and the rows' heights with their spacing.
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    -> CGSize
  {
    let width = proposal.width ?? .infinity
    let rows = rows(subviews.map { size($0, width: width) }, width: width)
    let height =
      rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
    return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
  }

  /// Places each row from the top-leading corner, its subviews from the start.
  public func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let sizes = subviews.map { size($0, width: bounds.width) }
    var y = bounds.minY
    for row in rows(sizes, width: bounds.width) {
      var x = bounds.minX
      for index in row.indices {
        subviews[index].place(
          at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(sizes[index]))
        x += sizes[index].width + spacing
      }
      y += row.height + spacing
    }
  }
}

/// A line of parts, each in its own colour: words in the line's colour, words in a tone's ink or
/// the accent, and quoted data in the face for quoted data. The app breaks its line into parts;
/// a tone always comes with words, so colour never carries the meaning alone.
public struct KeelPartsText: View {
  /// One part of the line.
  public enum Part: Sendable, Hashable {
    /// Words in the line's colour.
    case words(String)
    /// Words in a tone's ink; neutral is the muted role.
    case toned(String, StatusTone)
    /// Words in the accent role, such as a proposal's.
    case accented(String)
    /// Quoted data, in the face for quoted data in the line's colour.
    case quoted(String)

    /// The part's words.
    public var text: String {
      switch self {
      case .words(let text), .toned(let text, _), .accented(let text), .quoted(let text):
        return text
      }
    }
  }

  let parts: [Part]
  let role: TypeRole
  let color: KeyPath<ColorRoles, DesignColor>
  @Environment(\.keelTokens) private var tokens

  /// A line of `parts` set in `role`, its words in the colour role `color` names.
  public init(
    _ parts: [Part], role: TypeRole = .caption,
    color: KeyPath<ColorRoles, DesignColor> = \.muted
  ) {
    self.parts = parts
    self.role = role
    self.color = color
  }

  /// The parts joined, as one text.
  nonisolated public static func plain(_ parts: [Part]) -> String {
    parts.map(\.text).joined()
  }

  /// The line as an attributed string in `tokens`' colours and faces.
  nonisolated static func attributed(
    _ parts: [Part], role: TypeRole, color: KeyPath<ColorRoles, DesignColor>,
    _ tokens: DesignTokens
  ) -> AttributedString {
    let roles = tokens.color
    var line = AttributedString()
    for part in parts {
      var run = AttributedString(part.text)
      switch part {
      case .words: run.foregroundColor = Color(roles[keyPath: color])
      case .toned(_, let tone): run.foregroundColor = Color(tone.colors(roles).ink)
      case .accented: run.foregroundColor = Color(roles.accent)
      case .quoted:
        run.foregroundColor = Color(roles[keyPath: color])
        run.font = tokens.font(.mono)
      }
      line += run
    }
    return line
  }

  /// The line.
  public var body: some View {
    Text(Self.attributed(parts, role: role, color: color, tokens))
      .keelType(role)
      .accessibilityLabel(Text(verbatim: Self.plain(parts)))
  }
}
