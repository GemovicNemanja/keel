import AppKit
import Combine
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// A stroked drawing centred on a 24 point grid, standing in for an app's mark: a ring and a
/// line across it, so the flow has two parts to travel.
let ringMark = GlyphDrawing(
  grid: 24,
  parts: [
    .stroke(
      "M 12 4 C 16.42 4 20 7.58 20 12 C 20 16.42 16.42 20 12 20 C 7.58 20 4 16.42 4 12 C 4 7.58 7.58 4 12 4 Z",
      lineWidth: 2),
    .stroke("M 8 12 L 16 12", lineWidth: 2),
  ])

/// Stands in for the status item's button, recording the words put on it.
@MainActor
final class StandInHolder: KeelStatusIconHolding {
  var label: String?
  func accessibilityLabel() -> String? { label }
  func setAccessibilityLabel(_ accessibilityLabel: String?) { label = accessibilityLabel }
}

/// The Mac's Reduce Motion setting as a test sets it.
@MainActor
final class ReduceMotion {
  var on = true
}

/// Stands in for the app's ticker: it records the follower's flow and ticks only when a test
/// fires it, at the time the test gives.
@MainActor
final class StandInTicker {
  var running = false
  var starts = 0
  weak var follower: KeelStatusIconFollower?

  func flowing(_ on: Bool) {
    if on && !running { starts += 1 }
    running = on
  }

  func fire(at time: TimeInterval) {
    guard running else { return }
    follower?.turn(at: time)
  }
}

/// The alpha of each pixel of `image` drawn at 2x, row by row from its top.
@MainActor
func alphas(_ image: NSImage) throws -> [[UInt8]] {
  let rep = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 2),
      pixelsHigh: Int(image.size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
      bitsPerPixel: 0))
  rep.size = image.size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  image.draw(in: NSRect(origin: .zero, size: image.size))
  NSGraphicsContext.restoreGraphicsState()
  return (0..<rep.pixelsHigh).map { y in
    (0..<rep.pixelsWide).map { x in
      UInt8(((rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) * 255).rounded())
    }
  }
}

@MainActor @Suite struct StatusIconImages {
  let icon = KeelStatusIcon(drawing: ringMark)
  let idle = KeelStatusMarks(running: false, needsYou: false)
  let running = KeelStatusMarks(running: true, needsYou: false)
  let waiting = KeelStatusMarks(running: false, needsYou: true)
  let both = KeelStatusMarks(running: true, needsYou: true)

  @Test func theIconIsOneTemplateImageOfOneSizeWhoseMarksChangeIt() throws {
    let images = KeelStatusIconImages(icon)
    #expect(icon.size == CGSize(width: 18, height: 20))
    for marks in [idle, running, waiting, both] {
      #expect(images.still(marks).isTemplate)
      #expect(images.still(marks).size == icon.size)
    }
    for needsYou in [false, true] {
      for frame in images.frames(needsYou: needsYou) {
        #expect(frame.isTemplate)
        #expect(frame.size == icon.size)
      }
    }
    #expect(images.frames(needsYou: false).count == 54, "30 frames a second over a loop of 1.8")
    #expect(try alphas(images.still(waiting)) != alphas(images.still(idle)), "the badge is drawn")
  }

  /// Every image carries a bitmap at 1x and one at 2x, so a Retina menu bar draws its own
  /// pixels; the same marks get the same image object.
  @Test func everyImageIsDrawnAheadAtEachDensityAndMadeOnce() {
    let images = KeelStatusIconImages(icon)
    var all = [idle, running, waiting, both].map(images.still)
    all += images.frames(needsYou: false) + images.frames(needsYou: true)
    for (index, image) in all.enumerated() {
      let bitmaps = image.representations.compactMap { $0 as? NSBitmapImageRep }
      #expect(bitmaps.count == image.representations.count, "image \(index) holds only bitmaps")
      #expect(bitmaps.map { [$0.pixelsWide, $0.pixelsHigh] } == [[18, 20], [36, 40]])
    }
    #expect(images.still(running) === images.still(running))
    #expect(images.still(idle) !== images.still(waiting))
    let again = images.frames(needsYou: false)
    #expect(zip(again, images.frames(needsYou: false)).allSatisfy { $0 === $1 }, "drawn once")
  }

  /// The drawing sits at the image's middle in every state and frame, the badge alone off it,
  /// and the badge takes nothing from the drawing around its square.
  @Test func theDrawingIsCentredAndTheBadgeLeavesItBe() throws {
    let images = KeelStatusIconImages(icon)
    let size = icon.size
    let badge = icon.badgeRect
    #expect(badge.size == CGSize(width: 8, height: 8))
    #expect(badge.maxX == size.width && badge.minY == 0, "at the image's top right")
    let inBadge = { (x: Int, y: Int) in
      badge.contains(CGPoint(x: (CGFloat(x) + 0.5) / 2, y: (CGFloat(y) + 0.5) / 2))
    }
    var pairs = [(images.still(idle), images.still(waiting))]
    pairs += zip(images.frames(needsYou: false), images.frames(needsYou: true)).map { ($0, $1) }
    for (index, (plain, badged)) in pairs.enumerated() {
      let drawn = try alphas(plain)
      let marked = try alphas(badged)
      var minX = Int.max
      var maxX = Int.min
      var minY = Int.max
      var maxY = Int.min
      var untouched = true
      for (y, row) in drawn.enumerated() {
        for (x, alpha) in row.enumerated() {
          if !inBadge(x, y) && marked[y][x] != alpha { untouched = false }
          guard alpha > 0 else { continue }
          minX = min(minX, x)
          maxX = max(maxX, x)
          minY = min(minY, y)
          maxY = max(maxY, y)
        }
      }
      #expect(untouched, "image \(index): the badge leaves the drawing be")
      #expect(abs(CGFloat(minX + maxX + 1) / 4 - size.width / 2) <= 0.5, "image \(index) across")
      #expect(abs(CGFloat(minY + maxY + 1) / 4 - size.height / 2) <= 0.5, "image \(index) down")
    }
  }

  /// The flow is the drawing dimmed with a solid segment on each stroked part: each frame puts
  /// it further along, none is the solid drawing, and the still frame is the one at its phase.
  @Test func theFlowsSegmentMovesAlongTheDimmedDrawing() throws {
    let images = KeelStatusIconImages(icon)
    let frames = try [0, 0.33, 0.66].map {
      try alphas(images.image(needsYou: false, phase: $0))
    }
    let solid = try alphas(images.still(idle))
    #expect(frames[0] != frames[1] && frames[1] != frames[2] && frames[0] != frames[2])
    let ink = { (alphas: [[UInt8]]) in Double(alphas.joined().map(Int.init).reduce(0, +)) }
    for frame in frames {
      #expect(frame != solid, "a flowing frame is never the solid drawing")
      let share = ink(frame) / ink(solid)
      #expect(share > 0.4 && share < 0.7, "about 0.3 + 0.7 x 0.34 of the ink")
      #expect(frame.joined().max() == 255, "the segment is solid")
      #expect(frame.joined().contains { (70...82).contains($0) }, "the rest is at 30%")
    }
    #expect(try alphas(images.still(running)) == frames[1], "the still frame is at its phase")
    #expect(try alphas(images.frames(needsYou: false)[0]) == frames[0])
    let middle = (x: 28, y: 8)
    for frame in images.frames(needsYou: true) {
      #expect(try alphas(frame)[middle.y][middle.x] == 255, "the badge is on every frame")
    }
  }

  @Test func theSegmentAndTheFrameFollowThePhaseAndTheClock() {
    #expect(icon.pieces(phase: 0) == [0...0.34])
    #expect(icon.pieces(phase: 0.66) == [0.66...1])
    let wrapped = icon.pieces(phase: 0.8)
    #expect(wrapped.count == 2 && wrapped[0] == 0.8...1 && wrapped[1].lowerBound == 0)
    #expect(abs(wrapped[1].upperBound - 0.14) < 0.0001)
    #expect(icon.pieces(phase: 1.25) == icon.pieces(phase: 0.25))
    let interval = icon.frameInterval
    #expect(abs(interval - 1.0 / 30) < 0.000001)
    #expect(icon.frameIndex(elapsed: -1) == 0)
    #expect(icon.frameIndex(elapsed: 0.86 * interval) == 0, "more than an eighth early")
    #expect(icon.frameIndex(elapsed: 0.89 * interval) == 1, "an eighth early counts")
    #expect(icon.frameIndex(elapsed: 1.86 * interval) == 1, "late, the frame under way")
    #expect(icon.frameIndex(elapsed: 0.4) == 12)
    #expect(icon.frameIndex(elapsed: 1.77) == 53)
    #expect(icon.frameIndex(elapsed: 1.8) == 0, "one loop takes 1.8 seconds")
    #expect(icon.frameIndex(elapsed: 2.7) == 27)
  }

  /// Ticks of a display's refresh land a little early or late; each still puts its own frame,
  /// so a steady display shows every frame once, in order.
  @Test func everyFrameComesOnceInOrderOnASteadyTick() {
    let interval = icon.frameInterval
    let count = icon.frameCount
    for (early, late) in [(0.0, 0.0), (0.03, 0.03), (0.1, 0.1), (0.1, 0.8)] {
      let shown = (0..<(3 * count)).map { tick in
        icon.frameIndex(
          elapsed: (Double(tick) + (tick.isMultiple(of: 2) ? late : -early)) * interval)
      }
      #expect(Array(shown.dropFirst()) == (1..<(3 * count)).map { $0 % count })
    }
  }
}

@MainActor @Suite struct StatusIconFollowing {
  let icon = KeelStatusIcon(drawing: ringMark)
  let idle = KeelStatusMarks(running: false, needsYou: false)
  let running = KeelStatusMarks(running: true, needsYou: false)
  let both = KeelStatusMarks(running: true, needsYou: true)

  func follower(
    _ holder: StandInHolder? = nil, reduced: @escaping @MainActor () -> Bool = { false }
  ) -> (KeelStatusIconFollower, StandInTicker) {
    let ticker = StandInTicker()
    let follower = KeelStatusIconFollower(
      images: KeelStatusIconImages(icon), holders: { holder.map { [$0] } ?? [] },
      reducesMotion: reduced, flowing: { ticker.flowing($0) })
    ticker.follower = follower
    return (follower, ticker)
  }

  /// How many times the follower published a new image.
  final class Publications {
    var count = 0
    var watching: AnyCancellable?
    @MainActor init(_ follower: KeelStatusIconFollower) {
      watching = follower.objectWillChange.sink { [weak self] _ in self?.count += 1 }
    }
  }

  @Test func theDrawingFlowsOnlyWhileAnythingRuns() {
    let holder = StandInHolder()
    let (follower, ticker) = follower(holder)
    let interval = icon.frameInterval
    follower.follow(idle, label: "Idle")
    #expect(!ticker.running, "an idle icon does no work per frame")
    #expect(holder.label == "Idle")

    follower.follow(running, label: "One running")
    #expect(ticker.running && ticker.starts == 1)
    #expect(follower.image === follower.images.frames(needsYou: false)[0])
    #expect(holder.label == "One running")

    ticker.fire(at: 100)
    #expect(follower.frame == 0)
    ticker.fire(at: 100 + 4 * interval + 0.004)
    #expect(follower.frame == 4)
    let frame = follower.image
    let published = Publications(follower)
    follower.follow(running, label: "One running")
    #expect(follower.image === frame, "the same marks keep the frame")
    #expect(published.count == 0)
    #expect(ticker.starts == 1)

    ticker.fire(at: 100 + 13 * interval)
    follower.follow(both, label: "One waits, one runs")
    #expect(ticker.starts == 1 && follower.frame == 13, "the badge joins the flow where it was")
    #expect(follower.image(for: both) === follower.images.frames(needsYou: true)[13])

    follower.follow(idle, label: "Idle")
    #expect(!ticker.running)
    #expect(follower.image(for: idle) === follower.images.still(idle))

    follower.follow(running, label: nil)
    #expect(ticker.starts == 2 && follower.frame == 0, "started again from its first frame")
    follower.follow(nil, label: nil)
    #expect(!ticker.running)
    #expect(follower.image == nil)
    #expect(follower.marks == nil)
    #expect(follower.image(for: idle) === follower.images.still(idle))
  }

  @Test func eachTickPutsTheNextFrameOnceAndALateTickSkipsAhead() {
    let (follower, ticker) = follower()
    let interval = icon.frameInterval
    follower.follow(running, label: nil)
    let frames = follower.images.frames(needsYou: false)
    let start: TimeInterval = 5_000
    ticker.fire(at: start)
    let published = Publications(follower)
    for tick in 1...(2 * icon.frameCount) {
      ticker.fire(at: start + Double(tick) * interval)
      #expect(follower.image(for: running) === frames[tick % icon.frameCount])
    }
    #expect(published.count == 2 * icon.frameCount, "one image a tick, none twice")
    ticker.fire(at: start + 1.8 * 2 + 0.1 + interval)
    #expect(follower.frame == 4)
  }

  /// New marks handed between ticks never move the flow's phase.
  @Test func newMarksDuringARunKeepTheFlowsPhase() {
    let (follower, ticker) = follower()
    let interval = icon.frameInterval
    follower.follow(running, label: nil)
    ticker.fire(at: 7_000)
    let started = follower.loopStarted
    var shown: [Int] = []
    for tick in 1...(3 * icon.frameCount) {
      let marks = (tick / 20).isMultiple(of: 2) ? running : both
      follower.follow(marks, label: nil)
      #expect(follower.loopStarted == started)
      ticker.fire(at: 7_000 + Double(tick) * interval)
      shown.append(follower.frame)
      #expect(follower.image(for: marks) !== follower.images.still(marks), "never the still image")
    }
    #expect(ticker.starts == 1)
    #expect(shown == (1...(3 * icon.frameCount)).map { $0 % icon.frameCount })
  }

  /// A frame stays up for four ticks at 120 Hz and is published once.
  @Test func theFollowerPublishesOnlyANewImage() {
    let (follower, ticker) = follower()
    let published = Publications(follower)
    follower.follow(running, label: nil)
    #expect(published.count == 1)
    for tick in 0..<(4 * icon.frameCount) {
      ticker.fire(at: 9_000 + Double(tick) / 120)
      follower.follow(running, label: nil)
    }
    #expect(published.count == icon.frameCount)
  }

  @Test func aNewLabelReachesTheButtonWithTheSameImage() {
    let holder = StandInHolder()
    let (follower, _) = follower(holder)
    let waiting = KeelStatusMarks(running: false, needsYou: true)
    follower.follow(waiting, label: "One waits")
    let published = Publications(follower)
    follower.follow(waiting, label: "Two wait")
    #expect(published.count == 0)
    #expect(holder.label == "Two wait")
  }

  @Test func reduceMotionShowsTheStillFrame() {
    let setting = ReduceMotion()
    let (follower, ticker) = follower(reduced: { setting.on })
    follower.follow(both, label: nil)
    #expect(!ticker.running)
    #expect(follower.image(for: both) === follower.images.still(both))
    setting.on = false
    follower.follow(both, label: nil)
    #expect(ticker.running)
    ticker.fire(at: 10)
    setting.on = true
    ticker.fire(at: 10.2)
    #expect(!ticker.running, "the next tick stops the flow")
    #expect(follower.image(for: both) === follower.images.still(both))
  }

  /// The label draws the follower's frame, not the still image.
  @Test func theLabelDrawsTheFlowsFrame() throws {
    let (follower, ticker) = follower()
    follower.follow(running, label: nil)
    ticker.fire(at: 300)
    ticker.fire(at: 300 + 7 * icon.frameInterval)
    #expect(follower.frame == 7)
    func pixels(_ view: some View) throws -> Data {
      try OffscreenRenderer.render(view, appearance: .light).png
    }
    let frame = try pixels(Image(nsImage: follower.images.frames(needsYou: false)[7]))
    let still = try pixels(Image(nsImage: follower.images.still(running)))
    #expect(frame != still)
    #expect(
      try pixels(KeelStatusIconLabel(marks: running, label: "Running", follower: follower))
        == frame)
  }
}

/// The icon in each state, still and at three frames of its flow, drawn large in the ink on the
/// surface for review beside the canvas's menu bar icon artboards.
struct StatusIconSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let images = KeelStatusIconImages(KeelStatusIcon(drawing: ringMark))
    let states: [(String, NSImage)] =
      [
        ("idle", images.still(KeelStatusMarks(running: false, needsYou: false))),
        ("needs you", images.still(KeelStatusMarks(running: false, needsYou: true))),
        ("running, still", images.still(KeelStatusMarks(running: true, needsYou: false))),
        ("both, still", images.still(KeelStatusMarks(running: true, needsYou: true))),
      ] + [0, 18, 36].map { ("frame \($0)", images.frames(needsYou: false)[$0]) }
    Sheet(title: "Menu bar icon") {
      HStack(spacing: tokens.space.s16) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
          VStack(spacing: tokens.space.s6) {
            Image(nsImage: state.1).renderingMode(.template).resizable()
              .frame(width: state.1.size.width * 3, height: state.1.size.height * 3)
              .foregroundStyle(Color(tokens.color.ink))
              .padding(tokens.space.s8)
              .background(Color(tokens.color.surface))
            Text(verbatim: state.0).keelType(.caption).foregroundStyle(Color(tokens.color.muted))
          }
        }
      }
    }
  }
}
