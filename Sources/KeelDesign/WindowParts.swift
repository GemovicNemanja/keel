import KeelDesignConfig
import SwiftUI

extension EnvironmentValues {
  /// Whether `KeelWindowControls` draws the window's controls, as the design's pages draw them:
  /// three dots. A real window shows the system's controls there instead, so the slot stays
  /// empty; offscreen snapshots, which have no window, set this to draw the dots.
  @Entry public var keelDrawsWindowControls = false
}

/// The window controls' slot at a title bar's start: room for the system's three controls, which
/// a real window draws over it, or, with `keelDrawsWindowControls`, three dots on the raised fill
/// inside the edge, as the design's pages draw them. Either way it is as wide, so the title stays
/// where it is. A screen reader skips it.
public struct KeelWindowControls: View {
  @Environment(\.keelTokens) private var tokens
  @Environment(\.keelDrawsWindowControls) private var draws

  /// The slot.
  public init() {}

  /// Three dots, or room for them.
  public var body: some View {
    let roles = tokens.color
    HStack(spacing: tokens.space.s8) {
      ForEach(0..<3, id: \.self) { _ in
        Circle()
          .fill(Color(roles.raised))
          .overlay(Circle().strokeBorder(Color(roles.edge), lineWidth: 1))
          .frame(width: tokens.space.s12, height: tokens.space.s12)
      }
    }
    .opacity(draws ? 1 : 0)
    .accessibilityHidden(true)
  }
}

/// A pager for a window that shows one page at a time, for a title bar's end: the position, such
/// as "2 of 5", in the caption role in the muted ink between a previous and a next chevron. A
/// chevron with nowhere to go is off, in the muted role, and does nothing. The app gives the
/// words, each chevron's name for a screen reader, and what each does.
public struct KeelPager: View {
  let position: String
  let previousLabel: String
  let previous: (() -> Void)?
  let nextLabel: String
  let next: (() -> Void)?
  @Environment(\.keelTokens) private var tokens

  /// A pager at `position`, whose chevrons, named `previousLabel` and `nextLabel`, run
  /// `previous` and `next`; nil leaves a chevron off.
  public init(
    position: String, previousLabel: String, previous: (() -> Void)?, nextLabel: String,
    next: (() -> Void)?
  ) {
    self.position = position
    self.previousLabel = previousLabel
    self.previous = previous
    self.nextLabel = nextLabel
    self.next = next
  }

  /// The chevrons either side of the position.
  public var body: some View {
    HStack(spacing: tokens.space.s6) {
      chevron(.chevronLeft, label: previousLabel, action: previous)
      Text(verbatim: position).keelType(.caption).monospacedDigit()
        .foregroundStyle(Color(tokens.color.muted)).fixedSize()
      chevron(.chevronRight, label: nextLabel, action: next)
    }
  }

  func chevron(_ glyph: KeelGlyph, label: String, action: (() -> Void)?) -> some View {
    let ink = action == nil ? tokens.color.muted : tokens.color.body
    return Button {
      action?()
    } label: {
      GlyphView(glyph, size: tokens.line(.caption), color: Color(ink))
        .contentShape(Rectangle())
    }
    .buttonStyle(.wholeLabel)
    .disabled(action == nil)
    .accessibilityLabel(label)
  }
}

/// A footer's one sentence, for its leading slot: broken greedily, as the design's pages break it,
/// in the caption role, no wider than `width`, in the muted ink or a tone's.
public struct KeelFooterNote: View {
  let text: String
  let tone: StatusTone
  let width: CGFloat
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// A note reading `text` in `tone`'s ink, the muted role when neutral, at most `width` wide,
  /// its lines `lineHeight` times the caption size apart (nil: the face's own line).
  public init(
    _ text: String, tone: StatusTone = .neutral, width: CGFloat, lineHeight: Double? = nil
  ) {
    self.text = text
    self.tone = tone
    self.width = width
    self.lineHeight = lineHeight
  }

  /// The sentence in its lines.
  public var body: some View {
    GreedyText(text, role: .caption, lineHeight: lineHeight)
      .foregroundStyle(Color(tone.colors(tokens.color).ink))
      .frame(maxWidth: width, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A window's frame as the design's pages draw it around a window's content: the canvas fill at
/// the extra large radius inside the edge. A real window draws its own, so this is for offscreen
/// snapshots and previews.
public struct KeelWindowFrame<Content: View>: View {
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A frame around `content`.
  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  /// The content in its frame.
  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.xl)
    content
      .background(Color(tokens.color.canvas))
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color(tokens.color.edge), lineWidth: 1))
  }
}

/// A window's page: its title bar, its body padded on the canvas and the one thing that scrolls,
/// a question asked in place across the window, and its footer. The question and the footer stay
/// in view however long the body is. Escape runs `escape`, the app's close, which decides
/// nothing.
public struct KeelWindowPage<Bar: View, Content: View, Question: View, Footer: View>: View {
  let bar: Bar
  let content: () -> Content
  let question: Question
  let footer: Footer
  let escape: (() -> Void)?
  @Environment(\.keelTokens) private var tokens

  /// A page of `content` under `bar`, with `question` across the window above `footer`; Escape
  /// runs `escape`, and nothing when nil.
  public init(
    escape: (() -> Void)? = nil, @ViewBuilder bar: () -> Bar,
    @ViewBuilder content: @escaping () -> Content, @ViewBuilder question: () -> Question,
    @ViewBuilder footer: () -> Footer
  ) {
    self.bar = bar()
    self.content = content
    self.question = question()
    self.footer = footer()
    self.escape = escape
  }

  /// The bar, the body, the question and the footer.
  public var body: some View {
    VStack(spacing: 0) {
      bar
      KeelScrollingBody {
        content()
          .padding(.horizontal, tokens.space.s24)
          .padding(.vertical, tokens.space.s20)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      question
      footer
    }
    .background(Color(tokens.color.canvas))
    .background {
      if let escape {
        Button("") { escape() }
          .keyboardShortcut(.cancelAction)
          .opacity(0)
          .accessibilityHidden(true)
      }
    }
  }
}

extension KeelWindowPage where Question == EmptyView {
  /// A page of `content` under `bar` above `footer`, with no question; Escape runs `escape`.
  public init(
    escape: (() -> Void)? = nil, @ViewBuilder bar: () -> Bar,
    @ViewBuilder content: @escaping () -> Content, @ViewBuilder footer: () -> Footer
  ) {
    self.init(
      escape: escape, bar: bar, content: content, question: { EmptyView() }, footer: footer)
  }
}

/// A small window that asks one question: its title in the heading role at semibold weight in
/// the ink, its sentence in the body role in the muted ink, and why the last answer failed in the
/// danger ink when there is one, on the surface; its buttons under them on the same surface with
/// no rule. The words scroll when they outgrow the window's bound, and the buttons stay in view.
/// The app gives the buttons, with the keyboard shortcuts each takes, and lays the window out at
/// its width with `keelCanvas(width:)`.
public struct KeelQuestion<Buttons: View>: View {
  let title: String
  let message: String
  let problem: String?
  let lineHeight: Double?
  let buttons: Buttons
  @Environment(\.keelTokens) private var tokens

  /// A question titled `title`, explained by `message`, with `problem` under it when given, and
  /// `buttons` at its end; the sentences' lines `lineHeight` times their size apart.
  public init(
    _ title: String, message: String, problem: String? = nil, lineHeight: Double? = nil,
    @ViewBuilder buttons: () -> Buttons
  ) {
    self.title = title
    self.message = message
    self.problem = problem
    self.lineHeight = lineHeight
    self.buttons = buttons()
  }

  /// The words, then the buttons.
  public var body: some View {
    let roles = tokens.color
    VStack(alignment: .leading, spacing: 0) {
      KeelScrollingBody {
        VStack(alignment: .leading, spacing: tokens.space.s8) {
          Text(verbatim: title).keelType(.heading, weight: .semibold)
            .foregroundStyle(Color(roles.ink))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          sentence(message, ink: roles.muted)
          if let problem { sentence(problem, ink: roles.danger) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(tokens.space.s24)
      }
      HStack(spacing: tokens.space.s8) {
        Spacer(minLength: 0)
        buttons
      }
      .padding(.horizontal, tokens.space.s24)
      .padding(.bottom, tokens.space.s20)
    }
    .background(Color(roles.surface))
  }

  func sentence(_ text: String, ink: DesignColor) -> some View {
    Text(verbatim: text).keelType(.body, lineHeight: lineHeight)
      .foregroundStyle(Color(ink))
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A page's heading: a line above it in the caption role in the muted ink, such as who asked and
/// when, when the app gives one; the title in the title role at semibold weight in the ink; and
/// the summary under it, 8 apart.
public struct KeelPageHeading<Above: View, Summary: View>: View {
  let title: String
  let above: Above
  let summary: Summary
  @Environment(\.keelTokens) private var tokens

  /// A heading titled `title`, with `above` over it and `summary` under it.
  public init(
    _ title: String, @ViewBuilder above: () -> Above, @ViewBuilder summary: () -> Summary
  ) {
    self.title = title
    self.above = above()
    self.summary = summary()
  }

  /// The line above, the title and the summary.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s8) {
      above.keelType(.caption).foregroundStyle(Color(tokens.color.muted))
      Text(verbatim: title).keelType(.title, weight: .semibold)
        .foregroundStyle(Color(tokens.color.ink))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      summary.keelType(.body).foregroundStyle(Color(tokens.color.muted))
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension KeelPageHeading where Above == EmptyView, Summary == Text {
  /// A heading titled `title` over the sentence `summary`, with nothing above it.
  public init(_ title: String, summary: String) {
    self.init(title, above: { EmptyView() }, summary: { Text(verbatim: summary) })
  }
}
