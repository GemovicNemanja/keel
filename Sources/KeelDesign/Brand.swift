import KeelDesignConfig
import SwiftUI

/// An app's mark in two tones of one ink (`spec/design/README.md` section 7.6): its back parts
/// drawn first in `brand.mark-back`, and its front parts over them in `brand.mark`, at `size`
/// points square with no tile, border or corner. The drawings are the app's, its mark's own
/// geometry with the stroke widths on its grid. A screen reader skips it; the lockup or the
/// control it sits in carries the name.
public struct KeelMark: View {
  let back: GlyphDrawing
  let front: GlyphDrawing
  let size: Double
  @Environment(\.keelTokens) private var tokens

  /// The mark whose `back` parts are drawn under its `front` ones, `size` points square.
  public init(back: GlyphDrawing, front: GlyphDrawing, size: Double) {
    self.back = back
    self.front = front
    self.size = size
  }

  /// The two drawings, back first, on one square.
  public var body: some View {
    ZStack {
      GlyphView(back, size: size, color: Color(tokens.brand.markBack))
      GlyphView(front, size: size, color: Color(tokens.brand.mark))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// An app's wordmark (section 7.6): `strong` in the bold weight directly before `rest` in the
/// regular one, with no space between them, in a role of the type scale, in `brand.wordmark` and
/// `brand.wordmark-rest`. It is tracked `tracking` points, `type.tracking.wordmark` when nil, on a
/// line `lineHeight` times its size, the face's own line when nil, and never wraps. A screen
/// reader hears its two parts as one word.
public struct KeelWordmark: View {
  let strong: String
  let rest: String
  let role: TypeRole
  let tracking: Double?
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// The wordmark of `strong` and `rest` in `role`.
  public init(
    strong: String, rest: String, role: TypeRole = .heading, tracking: Double? = nil,
    lineHeight: Double? = nil
  ) {
    self.strong = strong
    self.rest = rest
    self.role = role
    self.tracking = tracking
    self.lineHeight = lineHeight
  }

  /// The two parts as one line of text.
  public var body: some View {
    Text(Self.words(strong: strong, rest: rest, role: role, tokens: tokens))
      .tracking(tracking ?? tokens.type.tracking.wordmark)
      .keelType(role, lineHeight: lineHeight)
      .fixedSize()
  }

  /// The two parts, each in its own face and colour, as one string.
  static func words(strong: String, rest: String, role: TypeRole, tokens: DesignTokens)
    -> AttributedString
  {
    typealias Font = AttributeScopes.SwiftUIAttributes.FontAttribute
    typealias Ink = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
    var first = AttributedString(strong)
    first[Font.self] = tokens.font(role, weight: .bold)
    first[Ink.self] = Color(tokens.brand.wordmark)
    var second = AttributedString(rest)
    second[Font.self] = tokens.font(role)
    second[Ink.self] = Color(tokens.brand.wordmarkRest)
    return first + second
  }
}

/// A lockup (section 7.6): an app's mark, then `gap` points, `space.8` when nil, then its
/// wordmark, centred on one line. A screen reader hears it as one header named `name`.
public struct KeelLockup: View {
  let name: String
  let gap: Double?
  let mark: KeelMark
  let wordmark: KeelWordmark
  @Environment(\.keelTokens) private var tokens

  /// The lockup of `mark` and `wordmark`, heard as `name`.
  public init(name: String, gap: Double? = nil, mark: KeelMark, wordmark: KeelWordmark) {
    self.name = name
    self.gap = gap
    self.mark = mark
    self.wordmark = wordmark
  }

  /// The mark and the wordmark side by side.
  public var body: some View {
    HStack(alignment: .center, spacing: gap ?? tokens.space.s8) {
      mark
      wordmark
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: name))
    .accessibilityAddTraits(.isHeader)
  }
}
