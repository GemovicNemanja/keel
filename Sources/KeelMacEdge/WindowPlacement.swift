import CoreGraphics

/// The measures every window frame keeps to, which the app takes from its design.
public struct WindowBounds: Equatable, Sendable {
  /// The tallest a window is on a screen with room for it; a longer body scrolls inside it.
  public var tallest: CGFloat
  /// The room a window leaves above and below it on a screen too low for `tallest`.
  public var margin: CGFloat
  /// How far a new window steps right and down from an open one it would cover: the height of
  /// the title bar the app draws, so the open window's title bar and controls show above it.
  public var cascade: CGFloat

  /// Bounds of `tallest`, with `margin` above and below on a low screen and `cascade` between
  /// windows.
  public init(tallest: CGFloat, margin: CGFloat, cascade: CGFloat) {
    self.tallest = tallest
    self.margin = margin
    self.cascade = cascade
  }
}

/// How a window comes forward as the follower meets it.
enum WindowArrival: Equatable {
  /// The app becomes active and the window key: the person opened it or asked for it again.
  case withKeyboard
  /// In front of every app, leaving the keyboard where it is: the app opened it by itself.
  case quietly
  /// Where it is: an open window the snapshot only updates.
  case unmoved
}

/// Where a window goes and how tall it is, from the size its content asks for and the screen's
/// visible frame, with no window: every frame the follower gives is this, so none is ever taller
/// than its bound or reaches past the screen's edges.
enum WindowPlacement {
  /// The tallest a window may be on a screen whose visible frame is `visible`: `bounds.tallest`,
  /// and never more than the visible height less the margin above and below. With no screen,
  /// the bound alone.
  static func tallest(visible: CGRect?, bounds: WindowBounds) -> CGFloat {
    guard let visible else { return bounds.tallest }
    return max(0, min(bounds.tallest, visible.height - 2 * bounds.margin))
  }

  /// The window's frame for content of `content` size: as tall as the content and no taller than
  /// `tallest(visible:bounds:)`. A new window (`current` nil) sits centred across the visible
  /// frame and above its middle, as AppKit centres a window, with a quarter of the spare room and
  /// at least the margin above it, unless that covers one of the app's open windows, `others`,
  /// front to back: then it cascades from the frontmost one it covers. An open one keeps its top
  /// edge and its leading edge where it can. Either way the frame ends wholly inside `visible`,
  /// moved as little as that takes.
  static func frame(
    content: CGSize, current: CGRect?, visible: CGRect, others: [CGRect] = [],
    bounds: WindowBounds
  ) -> CGRect {
    let height = min(content.height, tallest(visible: visible, bounds: bounds))
    let size = CGSize(width: content.width, height: height)
    if let current {
      return inside(
        CGPoint(x: current.minX, y: current.maxY - height), size: size, visible: visible)
    }
    let above = max(bounds.margin, (visible.height - height) / 4)
    let centred = inside(
      CGPoint(x: visible.midX - size.width / 2, y: visible.maxY - above - height),
      size: size, visible: visible)
    guard let covered = others.first(where: { $0.intersects(centred) }) else { return centred }
    return cascaded(
      from: covered, size: size, visible: visible, others: others, step: bounds.cascade)
  }

  /// A new window's frame stepped from `covered`, the open window it would cover: `step` right and
  /// down from its top-left corner, again past any other open window whose top-left corner that
  /// lands within a step of, so no two title bars and no two sets of controls coincide; where the
  /// screen ends first, the same steps left and up instead. When neither way finds room, the
  /// first step, kept inside the screen.
  static func cascaded(
    from covered: CGRect, size: CGSize, visible: CGRect, others: [CGRect], step: CGFloat
  ) -> CGRect {
    let crowded = { (frame: CGRect) in
      others.contains { other in
        abs(other.minX - frame.minX) < step && abs(other.maxY - frame.maxY) < step
      }
    }
    var first: CGRect?
    for direction: CGFloat in [1, -1] {
      var topLeft = CGPoint(x: covered.minX, y: covered.maxY)
      for _ in 0...others.count {
        topLeft = CGPoint(x: topLeft.x + direction * step, y: topLeft.y - direction * step)
        let wanted = CGPoint(x: topLeft.x, y: topLeft.y - size.height)
        let placed = inside(wanted, size: size, visible: visible)
        if first == nil { first = placed }
        // Moved back by the screen's edge, the step is lost: try the other way.
        guard placed.origin == CGPoint(x: wanted.x.rounded(), y: wanted.y.rounded()) else { break }
        if !crowded(placed) { return placed }
      }
    }
    return first ?? inside(covered.origin, size: size, visible: visible)
  }

  /// The screen a new window opens on: for one the person opened (`withKeyboard`), the screen of
  /// the window their press was in, `origin`, when there is one, so a window opened from another
  /// opens beside it however the system ranks the screens; otherwise the screen the person is
  /// working on, `main`, which holds the key window, the menu bar panel's when a row opened it.
  static func opening<Screen>(_ arrival: WindowArrival, origin: Screen?, main: Screen?) -> Screen? {
    guard arrival == .withKeyboard, let origin else { return main }
    return origin
  }

  /// `size` at `origin`, moved as little as it takes to lie wholly inside `visible`, on whole
  /// points.
  static func inside(_ origin: CGPoint, size: CGSize, visible: CGRect) -> CGRect {
    let x = max(visible.minX, min(origin.x.rounded(), visible.maxX - size.width))
    let y = max(visible.minY, min(origin.y.rounded(), visible.maxY - size.height))
    return CGRect(origin: CGPoint(x: x, y: y), size: size)
  }
}
