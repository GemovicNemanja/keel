import SwiftUI

/// Its one subview measured to the whole point below its height, so content less than a point
/// taller than its room, which the pixel grid can leave it, counts as fitting: inside a
/// `ViewThatFits` it is laid out whole rather than in a scroll view that scrolls by a fraction of
/// a point.
public struct WholePoints: Layout {
  /// A layout for one subview.
  public init() {}

  /// The subview's size with its height rounded down to a whole point.
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    -> CGSize
  {
    let size = subviews.first?.sizeThatFits(proposal) ?? .zero
    return CGSize(width: size.width, height: size.height.rounded(.down))
  }

  /// Places the subview at the bounds' corner, offered the whole bounds.
  public func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews.first?.place(
      at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
  }
}

/// Two subviews on one line, the first at the start and the second at the end, each one line cut
/// short at its end when they don't both fit: each keeps its own width while both fit; otherwise
/// the narrower keeps its own when it takes no more than half the line and the other takes the
/// rest, and failing that each takes half.
public struct SharedLine: Layout {
  /// The space between the two.
  public var spacing: CGFloat

  /// A line with `spacing` points between its two subviews, the app's choice of a space step.
  public init(spacing: CGFloat) {
    self.spacing = spacing
  }

  /// The width each subview gets on a line `width` wide; their own widths with no width, or with
  /// other than two subviews.
  func widths(ideals: [CGFloat], in width: CGFloat?) -> [CGFloat] {
    guard let width, ideals.count == 2 else { return ideals }
    let room = max(0, width - spacing)
    if ideals[0] + ideals[1] <= room { return ideals }
    let half = room / 2
    if ideals[0] <= half { return [ideals[0], room - ideals[0]] }
    if ideals[1] <= half { return [room - ideals[1], ideals[1]] }
    return [half, half]
  }

  private func widths(_ subviews: Subviews, in width: CGFloat?) -> [CGFloat] {
    widths(ideals: subviews.map { $0.sizeThatFits(.unspecified).width }, in: width)
  }

  /// The line's width, the proposed one or the subviews' own, and the taller subview's height.
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    -> CGSize
  {
    let widths = widths(subviews, in: proposal.width)
    let heights = zip(subviews, widths).map { subview, width in
      subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
    let used = widths.reduce(0, +) + spacing * CGFloat(max(0, widths.count - 1))
    return CGSize(width: proposal.width ?? used, height: heights.max() ?? 0)
  }

  /// Places the first subview at the start and the last at the end, centred down the line.
  public func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let widths = widths(subviews, in: bounds.width)
    for (index, subview) in subviews.enumerated() {
      let last = index == subviews.count - 1 && index > 0
      subview.place(
        at: CGPoint(x: last ? bounds.maxX : bounds.minX, y: bounds.midY),
        anchor: last ? .trailing : .leading,
        proposal: ProposedViewSize(width: widths[index], height: nil)
      )
    }
  }
}
