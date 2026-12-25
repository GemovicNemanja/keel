import KeelDesignConfig
import SwiftUI

/// The bar of a window that walks through steps: one capsule a step, `s4` high and `s6` apart,
/// each step reached on the action fill and the rest on the raised one. The window's title says
/// which step it is, so a screen reader skips the bar.
public struct KeelStepBar: View {
  let reached: [Bool]
  @Environment(\.keelTokens) private var tokens

  /// A bar of `reached.count` steps, each filled when reached.
  public init(reached: [Bool]) {
    self.reached = reached
  }

  /// The steps across the width.
  public var body: some View {
    HStack(spacing: tokens.space.s6) {
      ForEach(Array(reached.enumerated()), id: \.offset) { _, filled in
        KeelProgressBar(fraction: filled ? 1 : 0)
      }
    }
    .accessibilityHidden(true)
  }
}

/// How far something has come: a capsule `s4` high on the raised fill, filled from its leading
/// edge on the action fill by `fraction`, from 0 to 1. A screen reader skips it; the words beside
/// it say how far.
public struct KeelProgressBar: View {
  let fraction: Double
  @Environment(\.keelTokens) private var tokens

  /// A bar `fraction` filled, held between 0 and 1.
  public init(fraction: Double) {
    self.fraction = fraction
  }

  /// The track and its fill.
  public var body: some View {
    Capsule()
      .fill(Color(tokens.color.raised))
      .overlay(alignment: .leading) {
        GeometryReader { proxy in
          Capsule()
            .fill(Color(tokens.color.action))
            .frame(width: proxy.size.width * min(1, max(0, fraction)))
        }
      }
      .frame(height: tokens.space.s4)
      .frame(maxWidth: .infinity)
      .accessibilityHidden(true)
  }
}

/// One of a list of numbered steps: its number in the section role at semibold weight in the body
/// ink on a round badge on the raised fill, then its words in the body role in the body ink, both
/// from the top. A screen reader reads the step's words.
public struct KeelNumberedStep: View {
  let number: String
  let text: String
  @Environment(\.keelTokens) private var tokens

  /// The step numbered `number`, which reads `text`.
  public init(_ number: String, text: String) {
    self.number = number
    self.text = text
  }

  /// The badge and the words.
  public var body: some View {
    let roles = tokens.color
    let badge = tokens.line(.body) + tokens.space.s4
    HStack(alignment: .top, spacing: tokens.space.s12) {
      Text(verbatim: number).keelType(.section, weight: .semibold)
        .foregroundStyle(Color(roles.body)).fixedSize()
        .frame(width: badge, height: badge)
        .background(Circle().fill(Color(roles.raised)))
        .accessibilityHidden(true)
      Text(verbatim: text).keelType(.body)
        .foregroundStyle(Color(roles.body))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Cards two to a row, `spacing` apart both ways, each column half the width less the gap, and
/// every card as tall as the tallest at that width: the grid is as tall as its rows, whatever
/// height it is offered, so no row spreads apart from the next and every card keeps one height. A
/// card fills the height it is offered, such as with `frame(maxHeight: .infinity)`.
public struct KeelCardGrid: Layout {
  /// The space between the columns and between the rows.
  public var spacing: CGFloat
  /// How many cards share a row.
  static let columns = 2

  /// A grid with `spacing` between its cards, the app's choice of a space step.
  public init(spacing: CGFloat) {
    self.spacing = spacing
  }

  /// A column's width in a grid `width` wide.
  func column(_ width: CGFloat) -> CGFloat {
    max(0, (width - spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns))
  }

  /// The one height every card takes: the tallest card's own at the column's width.
  func cell(_ subviews: Subviews, column: CGFloat) -> CGFloat {
    subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max()
      ?? 0
  }

  /// The proposed width, or two of the widest card's own with no width, and the rows' height.
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    -> CGSize
  {
    let own = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    let width = proposal.width ?? own * CGFloat(Self.columns) + spacing
    let rows = (subviews.count + Self.columns - 1) / Self.columns
    guard rows > 0 else { return CGSize(width: width, height: 0) }
    let cell = cell(subviews, column: column(width))
    return CGSize(width: width, height: cell * CGFloat(rows) + spacing * CGFloat(rows - 1))
  }

  /// Places the cards left to right, then top to bottom, each offered its column and the cell.
  public func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let column = column(bounds.width)
    let cell = cell(subviews, column: column)
    for (index, subview) in subviews.enumerated() {
      let x = bounds.minX + CGFloat(index % Self.columns) * (column + spacing)
      let y = bounds.minY + CGFloat(index / Self.columns) * (cell + spacing)
      subview.place(
        at: CGPoint(x: x, y: y), anchor: .topLeading,
        proposal: ProposedViewSize(width: column, height: cell))
    }
  }
}
