import AppKit
import Combine
import SwiftUI

/// The menu bar icon's look (`spec/design/README.md` section 14): an app's drawing as one template
/// image, the same size in every state, with an attention badge at its upper right while anything
/// waits, and while anything runs a flow: the drawing dimmed, a solid segment travelling along
/// each of its stroked parts, one loop in `loop` seconds turned at `framesPerSecond`.
public struct KeelStatusIcon: Sendable, Equatable {
  /// What the icon draws, on its own grid: its stroked parts carry the flow.
  public var drawing: GlyphDrawing
  /// The drawing's square in points.
  public var side: Double
  /// The badge's square, its ring included.
  public var badge: Double
  /// How far the badge reaches past the drawing's end and above its top; the image keeps the
  /// reach on both sides, so the drawing sits at its middle.
  public var badgeReach: CGSize
  /// How strongly the flowing drawing is drawn under its segment.
  public var dim: Double
  /// The segment's length, as a share of each stroked part's.
  public var segment: Double
  /// One loop of the segment, in seconds.
  public var loop: Double
  /// How many frames a second turn the loop.
  public var framesPerSecond: Double
  /// Where the segment starts where nothing moves, as a share of the part's length.
  public var stillPhase: Double
  /// The pixel densities every image carries a bitmap for.
  public var scales: [Double]

  /// An icon of `drawing` at `side` points, with the badge, flow and densities given; the
  /// defaults are the first consumer's: a 16 point drawing, an 8 point badge reaching 1 past
  /// and 2 above it, a 30% drawing under a segment of 34% looping in 1.8 seconds at 30 frames a
  /// second, still at a third of the way, drawn at 1x and 2x.
  public init(
    drawing: GlyphDrawing, side: Double = 16, badge: Double = 8,
    badgeReach: CGSize = CGSize(width: 1, height: 2), dim: Double = 0.3, segment: Double = 0.34,
    loop: Double = 1.8, framesPerSecond: Double = 30, stillPhase: Double = 0.33,
    scales: [Double] = [1, 2]
  ) {
    self.drawing = drawing
    self.side = side
    self.badge = badge
    self.badgeReach = badgeReach
    self.dim = dim
    self.segment = segment
    self.loop = loop
    self.framesPerSecond = framesPerSecond
    self.stillPhase = stillPhase
    self.scales = scales
  }

  /// The image's size in every state: the drawing with the badge's reach kept on both sides.
  /// macOS centres the whole image in the menu bar's highlight, so room kept only on the badge's
  /// side would put the drawing off its middle.
  public var size: CGSize {
    CGSize(width: side + 2 * badgeReach.width, height: side + 2 * badgeReach.height)
  }

  /// Where the drawing's square sits in the flipped image.
  var origin: CGPoint { CGPoint(x: badgeReach.width, y: badgeReach.height) }

  /// The badge's square, its ring included, in the flipped image: at the image's top right.
  var badgeRect: CGRect {
    CGRect(
      x: origin.x + side + badgeReach.width - badge, y: origin.y - badgeReach.height,
      width: badge, height: badge)
  }

  /// The frames one loop is drawn in, and how long each stays up.
  public var frameCount: Int { max(1, Int((loop * framesPerSecond).rounded())) }
  var frameInterval: Double { loop / Double(frameCount) }

  /// How far ahead of its frame's start a tick already counts as that frame, as a share of a
  /// frame: a display's ticks keep a steady phase against the loop, at 60 Hz landing an eighth
  /// and five eighths into a frame, so none falls on a boundary where jitter would choose.
  static let tickLead = 0.125

  /// The frame due `elapsed` seconds after the loop's first: the one under way, counted from
  /// `tickLead` of a frame ahead; a late tick puts the frame then due.
  public func frameIndex(elapsed: TimeInterval) -> Int {
    let turns = max(0, elapsed) / frameInterval + Self.tickLead
    return Int(turns.rounded(.down)) % frameCount
  }

  /// The shares of a part's length the segment covers starting at `phase`: one piece, or two
  /// where it runs past the end and on from the start, as a dash does.
  func pieces(phase: Double) -> [ClosedRange<Double>] {
    let start = phase - phase.rounded(.down)
    let end = start + segment
    guard end > 1 else { return [start...end] }
    return [start...1, 0...(end - 1)]
  }
}

/// What the icon says: whether anything runs, so it flows, and whether anything waits, so it
/// wears the badge. The words a screen reader hears are the app's, beside it.
public struct KeelStatusMarks: Sendable, Hashable {
  /// Something runs: the drawing flows.
  public var running: Bool
  /// Something waits for the person: the badge shows.
  public var needsYou: Bool

  /// Marks of `running` and `needsYou`.
  public init(running: Bool, needsYou: Bool) {
    self.running = running
    self.needsYou = needsYou
  }
}

/// Draws a `KeelStatusIcon`'s template images, each made once per icon and marks, so the same
/// state always gets the same image and a frame costs nothing while the drawing flows.
@MainActor
public final class KeelStatusIconImages {
  /// The icon drawn.
  public let icon: KeelStatusIcon
  private var stills: [KeelStatusMarks: NSImage] = [:]
  private var loops: [Bool: [NSImage]] = [:]

  /// The images of `icon`.
  public init(_ icon: KeelStatusIcon) {
    self.icon = icon
  }

  /// The image where nothing moves: the solid drawing while nothing runs, the still frame while
  /// anything does, with the badge while anything waits.
  public func still(_ marks: KeelStatusMarks) -> NSImage {
    if let made = stills[marks] { return made }
    let made = image(needsYou: marks.needsYou, phase: marks.running ? icon.stillPhase : nil)
    stills[marks] = made
    return made
  }

  /// One loop of the flow's frames, in order, frame `n` at phase `n / frameCount`, with the badge
  /// while anything waits.
  public func frames(needsYou: Bool) -> [NSImage] {
    if let made = loops[needsYou] { return made }
    let count = icon.frameCount
    let made = (0..<count).map { image(needsYou: needsYou, phase: Double($0) / Double(count)) }
    loops[needsYou] = made
    return made
  }

  /// One template image: with `phase`, the dimmed drawing with its segment starting that share
  /// of the way along each stroked part, and without, the solid drawing; a bitmap at each scale.
  func image(needsYou: Bool, phase: Double?) -> NSImage {
    let icon = self.icon
    let drawing = NSImage(size: icon.size, flipped: true) { _ in
      Self.draw(icon, phase: phase)
      if needsYou {
        // Ringed by 1 point of the menu bar's own colour, which shows through a cleared band.
        let dot = icon.badgeRect
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: dot).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSColor.black.setFill()
        NSBezierPath(ovalIn: dot.insetBy(dx: 1, dy: 1)).fill()
      }
      return true
    }
    let image = NSImage(size: icon.size)
    for scale in icon.scales {
      guard
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(icon.size.width * scale),
          pixelsHigh: Int(icon.size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
          bitsPerPixel: 0)
      else { continue }
      rep.size = icon.size
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
      drawing.draw(in: NSRect(origin: .zero, size: icon.size))
      NSGraphicsContext.restoreGraphicsState()
      image.addRepresentation(rep)
    }
    let made = image.representations.isEmpty ? drawing : image
    made.isTemplate = true
    return made
  }

  /// What is drawn for the icon on its grid, each path with its strength: the parts alone without
  /// `phase`; with it, the parts at `dim` under the segment's pieces of each stroked part.
  static func strokes(_ icon: KeelStatusIcon, phase: Double?) -> [(
    path: Path, part: GlyphPart, alpha: Double
  )] {
    icon.drawing.parts.flatMap { part -> [(path: Path, part: GlyphPart, alpha: Double)] in
      let path = GlyphPath.parse(part.data)
      guard let phase else { return [(path, part, 1)] }
      let dimmed = (path, part, icon.dim)
      guard part.lineWidth > 0, !part.filled else { return [dimmed] }
      return [dimmed]
        + icon.pieces(phase: phase).map {
          (path.trimmedPath(from: $0.lowerBound, to: $0.upperBound), part, 1)
        }
    }
  }

  /// The drawing in black at its side, flowing at `phase` when it has one.
  static func draw(_ icon: KeelStatusIcon, phase: Double?) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let scale = icon.side / icon.drawing.grid
    context.saveGState()
    context.translateBy(x: icon.origin.x, y: icon.origin.y)
    context.scaleBy(x: scale, y: scale)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    for stroke in strokes(icon, phase: phase) {
      let color = NSColor.black.withAlphaComponent(stroke.alpha).cgColor
      context.addPath(stroke.path.cgPath)
      if stroke.part.filled {
        context.setFillColor(color)
        context.fillPath()
        continue
      }
      context.setStrokeColor(color)
      context.setLineWidth(stroke.part.lineWidth)
      context.strokePath()
    }
    context.restoreGState()
  }
}

/// What holds the icon in the menu bar: the status item's button, or a stand-in in a test. The
/// follower puts only the words a screen reader hears there; the image is the label's.
@MainActor
public protocol KeelStatusIconHolding: AnyObject {
  /// The words a screen reader hears.
  func accessibilityLabel() -> String?
  /// Sets the words a screen reader hears.
  func setAccessibilityLabel(_ accessibilityLabel: String?)
}

extension NSButton: KeelStatusIconHolding {}

/// Holds the image the menu bar icon shows: the still image of the marks it was last handed, or
/// while anything runs and Reduce Motion is off the frame the flow is at. It publishes a new image
/// only when the image changes, so the menu bar extra puts the label's image on the status item's
/// button only for a new frame or new marks.
///
/// The frames are turned by the app's ticker, a hook where the motion attaches: `flowing` hears
/// true when the flow starts and false when it stops, and the ticker calls `turn(at:)` with the
/// time each tick reaches the screen, about `framesPerSecond` times a second, between the two.
/// Marks handed between ticks keep the frame the flow is at and the count it follows.
@MainActor
public final class KeelStatusIconFollower: ObservableObject {
  /// The icon's images.
  public let images: KeelStatusIconImages
  private let holders: @MainActor () -> [any KeelStatusIconHolding]
  private let reducesMotion: @MainActor () -> Bool
  private let flowing: @MainActor (Bool) -> Void
  /// The marks last followed; nil while the icon is out of the menu bar.
  public private(set) var marks: KeelStatusMarks?
  /// The image the label draws.
  @Published public private(set) var image: NSImage?
  /// The frame of the loop the flow is at.
  public private(set) var frame = 0
  /// Whether the flow is running: the ticker should be turning it.
  public private(set) var isFlowing = false
  /// When the loop's first frame was due, on the ticker's clock, set by the flow's first tick.
  private(set) var loopStarted: TimeInterval?

  /// A follower of `images`, putting its words on `holders` (the app's status items' buttons),
  /// asking `reducesMotion` each time, and telling the app's ticker through `flowing`.
  public init(
    images: KeelStatusIconImages, holders: @escaping @MainActor () -> [any KeelStatusIconHolding],
    reducesMotion: @escaping @MainActor () -> Bool = {
      NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    },
    flowing: @escaping @MainActor (Bool) -> Void
  ) {
    self.images = images
    self.holders = holders
    self.reducesMotion = reducesMotion
    self.flowing = flowing
  }

  /// The image the label draws for `marks`: the one held, or for other marks than those last
  /// followed, as before the first reaches the follower, their still image.
  public func image(for marks: KeelStatusMarks) -> NSImage {
    guard marks == self.marks, let image else { return images.still(marks) }
    return image
  }

  /// Holds the image for `marks`, or the frame its flow is at, and puts `label` on every holder
  /// saying another. Nil marks take the icon out of the menu bar: nothing is held, and the flow
  /// stops.
  public func follow(_ marks: KeelStatusMarks?, label: String?) {
    guard let marks else {
      stopFlowing()
      self.marks = nil
      hold(nil)
      return
    }
    self.marks = marks
    if marks.running, !reducesMotion() {
      if !isFlowing {
        frame = 0
        loopStarted = nil
        isFlowing = true
        flowing(true)
      }
      hold(images.frames(needsYou: marks.needsYou)[frame])
    } else {
      stopFlowing()
      hold(images.still(marks))
    }
    if let label {
      for holder in holders() where holder.accessibilityLabel() != label {
        holder.setAccessibilityLabel(label)
      }
    }
  }

  /// One tick of the flow at `time`, in seconds on the ticker's clock: the frame due then, or the
  /// still image once Reduce Motion is on.
  public func turn(at time: TimeInterval) {
    guard let marks, isFlowing else { return }
    let interval = images.icon.frameInterval
    let started = loopStarted ?? time - Double(frame) * interval
    loopStarted = started
    frame = images.icon.frameIndex(elapsed: time - started)
    follow(marks, label: nil)
  }

  private func stopFlowing() {
    if isFlowing {
      isFlowing = false
      flowing(false)
    }
    frame = 0
    loopStarted = nil
  }

  private func hold(_ next: NSImage?) {
    if image !== next { image = next }
  }
}

/// The icon's label in the menu bar: the image its follower holds, announced with the app's words.
/// The menu bar extra puts the label's image on the status item's button on every update and
/// each time AppKit redraws the menu bar's copies of the button, so the label is the only thing
/// that should put an image there.
public struct KeelStatusIconLabel: View {
  let marks: KeelStatusMarks
  let label: String
  @ObservedObject var follower: KeelStatusIconFollower

  /// The label for `marks`, heard as `label`, drawing what `follower` holds.
  public init(marks: KeelStatusMarks, label: String, follower: KeelStatusIconFollower) {
    self.marks = marks
    self.label = label
    self.follower = follower
  }

  /// The image.
  public var body: some View {
    Image(nsImage: follower.image(for: marks))
      .accessibilityLabel(Text(verbatim: label))
  }
}
