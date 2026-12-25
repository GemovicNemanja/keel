import AppKit
import CoreGraphics
import QuartzCore

/// A motion as it runs, drawn for a person to look at: a view, usually the content of a window
/// that is never ordered in, so the window server lists none and nothing shows, while SwiftUI runs
/// its own transitions on its own clock. The motion runs `slowed` times slower while it is drawn,
/// since one drawing can take longer than many frames, and each drawing's time is divided back. The
/// clock and the run loop's turn are injected, so tests drive the recorder with no wait.
@MainActor
public final class LiveFrameRecorder {
  /// One drawing: its time in the motion's own time, its image, and the window's frame then.
  public struct Shot {
    /// Seconds since the first drawing, in the motion's own time.
    public let time: TimeInterval
    /// The view as it was drawn.
    public let image: CGImage
    /// The frame of the window that held the view, in points.
    public let frame: CGRect
  }

  private let view: NSView
  private let frame: () -> CGRect
  private let slowed: Double
  private let rate: Double
  private let now: () -> TimeInterval
  private let turn: () -> Void
  private var start: TimeInterval?
  /// The drawings so far, in order.
  public private(set) var shots: [Shot] = []

  /// A recorder of `view`, with `frame` giving the frame of the window that holds it, for a motion
  /// slowed `slowed` times and laid out at `rate` frames a second. `now` reads the clock and `turn`
  /// lets the run loop run a little, by default the media clock and a turn of a 240th of a second.
  public init(
    view: NSView, frame: @escaping () -> CGRect, slowed: Double = 1,
    rate: Double = MotionTiming.rate,
    now: @escaping () -> TimeInterval = { CACurrentMediaTime() },
    turn: @escaping () -> Void = { RunLoop.main.run(until: Date(timeIntervalSinceNow: 1 / 240)) }
  ) {
    self.view = view
    self.frame = frame
    self.slowed = max(slowed, 1)
    self.rate = rate
    self.now = now
    self.turn = turn
  }

  /// Lets the motion run for `seconds` of its own time, calling `step` at each turn, as a harness
  /// steps a window's resize, and drawing the view each time it can, twice the clip's rate at
  /// most, which is enough to lay each frame from the drawing nearest it. Throws nothing; a turn
  /// whose view has no size draws nothing.
  public func record(_ seconds: TimeInterval, step: () -> Void = {}) {
    let until = now() + seconds * slowed
    repeat {
      turn()
      step()
      let moment = now()
      if start == nil { start = moment }
      let time = (moment - (start ?? moment)) / slowed
      if let last = shots.last, time - last.time < 1 / (2 * rate) { continue }
      view.layoutSubtreeIfNeeded()
      guard let image = try? OffscreenRenderer.image(of: view) else { continue }
      shots.append(Shot(time: time, image: image, frame: frame()))
    } while now() < until
  }

  /// The drawings laid at the clip's rate from the first: each frame is the last drawing at or
  /// before its time. Throws nothing.
  public func frames() -> [Shot] {
    guard let last = shots.last else { return [] }
    var index = 0
    return (0...Int((last.time * rate).rounded(.down))).map { frame in
      let time = Double(frame) / rate
      while index + 1 < shots.count, shots[index + 1].time <= time { index += 1 }
      return shots[index]
    }
  }

  /// The frame of a window resizing from `from` to `to`, `progress` of the way on an ease in and
  /// out, its top edge kept, as AppKit's animated resize moves a window on the screen; a window
  /// that is not on the screen is put at its new frame at once, so a harness steps it with this.
  /// Throws nothing.
  public static func resizing(from: CGRect, to: CGRect, progress: Double) -> CGRect {
    let t = min(max(progress, 0), 1)
    let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    let height = from.height + (to.height - from.height) * eased
    let width = from.width + (to.width - from.width) * eased
    return CGRect(x: to.minX, y: to.maxY - height, width: width, height: height)
  }

  /// `shots` laid on one canvas each, as large as the largest frame with `pad` round it, the
  /// window drawn from the canvas's top edge on a card of `card` at `corner` with `shadow` under
  /// it, over `background`, at `scale` pixels a point. Throws `SnapshotError` when a canvas
  /// cannot be made or written.
  public static func canvas(
    _ shots: [Shot], pad: CGFloat, corner: CGFloat, background: CGColor, card: CGColor,
    shadow: SurfaceShadow?, scale: CGFloat = Backdrop.scale
  ) throws(SnapshotError) -> [Snapshot] {
    let width = (shots.map(\.frame.width).max() ?? 0) + 2 * pad
    let height = (shots.map(\.frame.height).max() ?? 0) + 2 * pad
    var laid: [Snapshot] = []
    for shot in shots {
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
          data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8,
          bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { throw .noBitmap }
      context.scaleBy(x: scale, y: scale)
      context.setFillColor(background)
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      let rect = CGRect(
        x: pad, y: height - pad - shot.frame.height, width: shot.frame.width,
        height: shot.frame.height)
      let shape = CGPath(
        roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
      context.saveGState()
      if let shadow {
        context.setShadow(
          offset: CGSize(width: 0, height: -shadow.y), blur: shadow.blur, color: shadow.color)
      }
      context.addPath(shape)
      context.setFillColor(card)
      context.fillPath()
      context.restoreGState()
      context.saveGState()
      context.addPath(shape)
      context.clip()
      context.draw(shot.image, in: rect)
      context.restoreGState()
      guard let image = context.makeImage() else { throw .noBitmap }
      laid.append(try Snapshot(image))
    }
    return laid
  }
}
