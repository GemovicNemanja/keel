import AppKit
import Foundation
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelDesign

// The design's motion (spec/design/README.md section 7.5): the tokens' springs and their Reduce
// Motion fallbacks as plain values, a selection's two edges stepped on a stand-in ticker with time
// as an argument, the switch's one thumb and still words drawn with no window, and that no other
// source names a spring, a curve or a duration. What a test can't judge is the feel, which the
// owner checks in a running app.

typealias Edges = EdgeSprings.Edges

let fullMotion = MotionLook(reduceMotion: false)
let reducedMotion = MotionLook(reduceMotion: true)

/// The default design's motion tokens.
func defaultMotion() throws -> MotionTokens {
  try tokens(.light).motion
}

@Suite struct MotionTokensAndAnimations {
  @Test func theTokensAreTheSpecsSprings() throws {
    let motion = try defaultMotion()
    let springs: [(DesignSpring, Double, Double)] = [
      (motion.selectFront, 0.26, 0.12), (motion.selectBack, 0.36, 0), (motion.state, 0.24, 0),
      (motion.revealIn, 0.3, 0), (motion.revealOut, 0.2, 0), (motion.list, 0.35, 0),
    ]
    for (spring, duration, bounce) in springs {
      #expect(abs(spring.duration - duration) < 1e-9)
      #expect(abs(spring.bounce - bounce) < 1e-9)
      let made = KeelMotion.spring(spring)
      #expect(abs(made.duration - duration) < 1e-9 && abs(made.bounce - bounce) < 1e-9)
    }
    #expect(motion.pressedOpacity == 0.85)
    #expect(motion.pressRelease == 0.12)
    #expect(motion.fade == 0.15)
    #expect(motion.fadeOut == 0.1)
    #expect(motion.tooltipIn == 0.12 && motion.tooltipOut == 0.08)
    #expect(motion.spinPeriod == 1)
    #expect(motion.rise == 6)
    #expect(motion.drop == 4)
  }

  /// The front edge is the stiffer spring, only it has any bounce, and everything that leaves is
  /// quicker than what arrives.
  @Test func onlyTheSelectionsFrontEdgeBouncesAndExitsAreFaster() throws {
    let motion = try defaultMotion()
    let front = KeelMotion.spring(motion.selectFront)
    #expect(front.stiffness > KeelMotion.spring(motion.selectBack).stiffness)
    let others = [motion.selectBack, motion.state, motion.revealIn, motion.revealOut, motion.list]
    #expect(motion.selectFront.bounce > 0)
    #expect(others.allSatisfy { $0.bounce == 0 }, "every other spring has no bounce")
    #expect(motion.revealOut.duration < motion.revealIn.duration)
    #expect(motion.fadeOut < motion.fade)
    #expect(motion.tooltipOut < motion.tooltipIn)
    // Small things move faster than large ones.
    #expect(motion.state.duration < motion.revealIn.duration)
    #expect(motion.revealIn.duration < motion.list.duration)
  }

  @Test func eachTokenResolvesToItsSpringOrItsReduceMotionFallback() throws {
    let motion = try defaultMotion()
    func spring(_ value: DesignSpring) -> Animation { .spring(KeelMotion.spring(value)) }
    #expect(KeelMotion.animation(.select, motion, fullMotion) == spring(motion.selectBack))
    #expect(KeelMotion.animation(.state, motion, fullMotion) == spring(motion.state))
    #expect(KeelMotion.animation(.reveal, motion, fullMotion) == spring(motion.revealIn))
    #expect(KeelMotion.exit(.reveal, motion, fullMotion) == spring(motion.revealOut))
    #expect(KeelMotion.animation(.list, motion, fullMotion) == spring(motion.list))
    #expect(KeelMotion.exit(.list, motion, fullMotion) == spring(motion.list))
    #expect(KeelMotion.animation(.press, motion, fullMotion) == .easeOut(duration: 0.12))

    #expect(KeelMotion.animation(.select, motion, reducedMotion) == .easeInOut(duration: 0.15))
    #expect(KeelMotion.animation(.state, motion, reducedMotion) == .easeInOut(duration: 0.15))
    #expect(KeelMotion.animation(.reveal, motion, reducedMotion) == .easeOut(duration: 0.15))
    #expect(KeelMotion.exit(.reveal, motion, reducedMotion) == .easeIn(duration: 0.1))
    #expect(KeelMotion.animation(.list, motion, reducedMotion) == .easeInOut(duration: 0.15))
    #expect(
      KeelMotion.animation(.press, motion, reducedMotion) == .easeOut(duration: 0.12),
      "opacity is not motion")
    #expect(KeelMotion.tooltip(shown: true, motion) == .easeOut(duration: 0.12))
    #expect(KeelMotion.tooltip(shown: false, motion) == .easeIn(duration: 0.08))
  }

  @Test func aRevealDropsARowRisesAndNothingElseTravels() throws {
    let motion = try defaultMotion()
    #expect(KeelMotion.distance(.reveal, motion) == 4)
    #expect(KeelMotion.distance(.list, motion) == 6)
    for token in [KeelMotionToken.select, .state, .press] {
      #expect(KeelMotion.distance(token, motion) == 0)
    }
  }

  @Test func anAppsDesignChangesTheMotion() throws {
    let motion = try tokens(.light, #""motion": {"state": {"duration": 0.5}, "fade": 0.3}"#).motion
    #expect(
      KeelMotion.animation(.state, motion, fullMotion)
        == .spring(Spring(duration: 0.5, bounce: 0)))
    #expect(KeelMotion.animation(.state, motion, reducedMotion) == .easeInOut(duration: 0.3))
  }

  @Test func theLoaderTurnsOnceAPeriodAndHoldsStillWhenItShould() {
    #expect(abs(KeelMotion.spinAngle(at: 0, period: 1)) < 1e-9)
    #expect(abs(KeelMotion.spinAngle(at: 0.25, period: 1) - 90) < 1e-9)
    #expect(abs(KeelMotion.spinAngle(at: 10.5, period: 1) - 180) < 1e-6)
    #expect(abs(KeelMotion.spinAngle(at: 3, period: 2) - 180) < 1e-6)
    #expect(KeelMotion.spinAngle(at: 3, period: 0) == 0)
    #expect(KeelMotion.spinIsStill(reducedMotion, MotionOverrides()), "Reduce Motion stops it")
    #expect(!KeelMotion.spinIsStill(fullMotion, MotionOverrides()))
    #expect(
      KeelMotion.spinIsStill(fullMotion, MotionOverrides(still: true)),
      "a drawn image never depends on when it was drawn")
  }
}

/// An arriving view is drawn by one modifier from nothing to in place: transparent and moved its
/// distance from its edge at the start, opaque and in place at the end.
@MainActor @Suite struct Arrivals {
  func drawn(_ progress: Double, _ edge: VerticalEdge) -> CGRect {
    var frame = CGRect.zero
    // Read from inside, where the arrival's offset moves what it draws.
    let view = Color.red.frame(width: 10, height: 10)
      .onGeometryChange(for: CGRect.self) {
        $0.frame(in: .global)
      } action: {
        frame = $0
      }
      .modifier(Arrival(progress: progress, distance: 6, edge: edge))
      .frame(width: 10, height: 30)
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(x: 0, y: 0, width: 10, height: 30)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
    return frame
  }

  @Test func anArrivalGoesFromItsEdgeToItsPlace() {
    let placed = drawn(1, .top)
    #expect(abs(drawn(0, .top).minY - (placed.minY - 6)) < 0.01, "a row comes down from the top")
    #expect(abs(drawn(0, .bottom).minY - (placed.minY + 6)) < 0.01, "a strip comes up from below")
    #expect(abs(drawn(0.5, .top).minY - (placed.minY - 3)) < 0.01)
  }
}

/// Stands in for the display: it ticks only when a test fires it.
@MainActor final class ManualTicker: MotionTicking {
  private var tick: (@MainActor (TimeInterval) -> Void)?
  private(set) var starts = 0
  private(set) var rate: Double?

  var isRunning: Bool { tick != nil }

  func start(rate: Double, _ tick: @escaping @MainActor (TimeInterval) -> Void) {
    self.rate = rate
    self.tick = tick
    starts += 1
  }

  func stop() {
    tick = nil
  }

  func fire(at time: TimeInterval) {
    tick?(time)
  }
}

@MainActor @Suite struct SelectionEdges {
  /// Three options as a menu lays out System, Light and Dark: not as wide as each other.
  static let options = [
    Edges(leading: 0, trailing: 56), Edges(leading: 58, trailing: 100),
    Edges(leading: 102, trailing: 142),
  ]

  /// Three options as wide as each other, 50 apart: the spec's one option's move.
  static let even = [
    Edges(leading: 0, trailing: 44), Edges(leading: 50, trailing: 94),
    Edges(leading: 100, trailing: 144),
  ]

  /// A thumb placed on `from`, then sent to `to`, stepped at 120 Hz from time 0 until `until`: the
  /// edges at each tick, and the time each was put up.
  func run(_ options: [Edges], from: Int, to: Int, until: TimeInterval) throws -> (
    springs: EdgeSprings, ticker: ManualTicker, frames: [(TimeInterval, Edges)]
  ) {
    let motion = try defaultMotion()
    let ticker = ManualTicker()
    let springs = EdgeSprings(ticker: ticker)
    springs.follow(options[from], chosen: from, reduceMotion: false, motion)
    springs.follow(options[to], chosen: to, reduceMotion: false, motion)
    var frames: [(TimeInterval, Edges)] = []
    var time: TimeInterval = 0
    while time <= until, ticker.isRunning {
      time += 1 / 120
      ticker.fire(at: time)
      frames.append((time, springs.edges ?? options[from]))
    }
    return (springs, ticker, frames)
  }

  /// One option's move, 50 between options as wide as each other: the thumb stretches by about
  /// 11, the front edge ahead of the back by that much, and never shrinks below its width.
  @Test func theThumbStretchesByAboutAQuarterOfTheWay() throws {
    for (from, to) in [(0, 1), (1, 0), (1, 2), (2, 1)] {
      let (_, _, frames) = try run(Self.even, from: from, to: to, until: 2)
      let width = Self.even[0].width
      let stretch = frames.map { $0.1.width - width }.max() ?? 0
      #expect(stretch > 8, "\(from) to \(to): the thumb stretches")
      #expect(stretch < 14, "\(from) to \(to): by about a quarter of the way")
      #expect(frames.allSatisfy { $0.1.width > width - 0.5 }, "\(from) to \(to): never shrinks")
    }
  }

  @Test func theThumbKeepsItsShapeAndSettlesWithinTheBound() throws {
    for (from, to) in [(0, 1), (1, 0), (1, 2), (2, 1), (0, 2), (2, 0)] {
      let (springs, ticker, frames) = try run(Self.options, from: from, to: to, until: 2)
      let start = Self.options[from]
      let end = Self.options[to]
      #expect(frames.allSatisfy { $0.1.leading < $0.1.trailing }, "its edges never cross")
      // The front edge, the one in the direction of travel, overshoots by less than a point.
      let right = end.center > start.center
      let overshoot =
        frames.map { right ? $0.1.trailing - end.trailing : end.leading - $0.1.leading }.max() ?? 0
      #expect(overshoot < 1, "\(from) to \(to): its front barely overshoots")
      let late = frames.filter { $0.0 >= 0.45 }
      #expect(
        late.allSatisfy {
          abs($0.1.leading - end.leading) < 0.5 && abs($0.1.trailing - end.trailing) < 0.5
        }, "\(from) to \(to): both edges are within half a point by 0.45 s")
      #expect(!ticker.isRunning, "the ticker stops once it settles")
      #expect(springs.edges == end, "and the edges rest on their target")
      #expect(ticker.starts == 1)
      #expect(ticker.rate == KeelMotion.selectRate)
    }
  }

  @Test func theEdgeThatLeadsTheWayTakesTheFrontSpring() throws {
    let motion = try defaultMotion()
    let front = KeelMotion.spring(motion.selectFront)
    let back = KeelMotion.spring(motion.selectBack)
    let rightward = EdgeSprings.springs(from: Self.options[0], to: Self.options[2], motion)
    #expect(rightward.trailing == front && rightward.leading == back)
    let leftward = EdgeSprings.springs(from: Self.options[2], to: Self.options[0], motion)
    #expect(leftward.leading == front && leftward.trailing == back)
  }

  /// A new choice mid-flight carries each edge on from where it is at the speed it has, its
  /// springs swapped for the new direction, and the next ticks move on without a jump.
  @Test func aNewChoiceMidFlightCarriesEachEdgeOn() throws {
    let motion = try defaultMotion()
    let ticker = ManualTicker()
    let springs = EdgeSprings(ticker: ticker)
    springs.follow(Self.options[0], chosen: 0, reduceMotion: false, motion)
    springs.follow(Self.options[2], chosen: 2, reduceMotion: false, motion)
    var time: TimeInterval = 0
    for _ in 0..<12 {
      time += 1 / 120
      ticker.fire(at: time)
    }
    let flying = try #require(springs.edges)
    let speed = springs.velocity
    #expect(speed.trailing > 0, "it is on its way right")
    springs.follow(Self.options[0], chosen: 0, reduceMotion: false, motion)
    #expect(springs.edges == flying, "a new choice moves nothing at once")
    #expect(springs.velocity == speed, "and keeps each edge's speed")
    #expect(
      springs.springs.leading == KeelMotion.spring(motion.selectFront),
      "the leading edge now leads the way")
    #expect(ticker.starts == 1, "the ticker it was on goes on")
    time += 1 / 120
    ticker.fire(at: time)
    let next = try #require(springs.edges)
    #expect(
      abs(next.trailing - flying.trailing) < abs(speed.trailing) / 120 * 1.5,
      "the next tick moves on from where it was at about the speed it had")
    while ticker.isRunning, time < 3 {
      time += 1 / 120
      ticker.fire(at: time)
    }
    #expect(springs.edges == Self.options[0], "it settles on the new choice")
  }

  @Test func placementWithoutAChoiceAndUnderReduceMotionDoesNotMove() throws {
    let motion = try defaultMotion()
    let ticker = ManualTicker()
    let springs = EdgeSprings(ticker: ticker)
    springs.follow(Self.options[1], chosen: 1, reduceMotion: false, motion)
    #expect(springs.edges == Self.options[1], "the first placement is where the choice is")
    #expect(!ticker.isRunning, "and starts no ticker")
    let wider = Edges(leading: 58, trailing: 104)
    springs.follow(wider, chosen: 1, reduceMotion: false, motion)
    #expect(springs.edges == wider, "a frame that moved for another reason is followed at once")
    #expect(!ticker.isRunning)
    springs.follow(Self.options[2], chosen: 2, reduceMotion: true, motion)
    #expect(springs.edges == Self.options[2], "Reduce Motion puts the thumb there at once")
    #expect(!ticker.isRunning)
    #expect(ticker.starts == 0)
    springs.follow(Self.options[0], chosen: 0, reduceMotion: false, motion)
    #expect(springs.isMoving, "a new choice moves it")
    springs.jump(to: Self.options[0])
    #expect(!springs.isMoving, "a jump stops it")
  }
}

@MainActor @Suite struct SwitchMotion {
  /// A switch over three words in the menu panel's environment, glass or solid.
  func host(
    chosen: String, springs: EdgeSprings, reduceTransparency: Bool
  ) throws -> NSHostingView<some View> {
    let view = KeelSegmentedSwitch(
      "Appearance", selection: .constant(chosen), options: ["System", "Light", "Dark"],
      title: { $0 }, springs: springs
    )
    .environment(\.keelInMenuPanel, true)
    .environment(\.keelTokens, try tokens(.light))
    .environment(\.keelGlassOverrides, GlassOverrides(reduceTransparency: reduceTransparency))
    .environment(\.keelMotionOverrides, MotionOverrides(reduceMotion: false))
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: .zero, size: host.fittingSize)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    host.layoutSubtreeIfNeeded()
    return host
  }

  /// Every segment is as wide selected as not, so the words hold still while the thumb moves
  /// under them.
  @Test func everySegmentHoldsItsSelectedWidth() throws {
    let springs = EdgeSprings(ticker: ManualTicker())
    for reduce in [false, true] {
      let first = try host(chosen: "System", springs: springs, reduceTransparency: reduce)
      let width = first.fittingSize.width
      for chosen in ["Light", "Dark"] {
        let other = try host(
          chosen: chosen, springs: EdgeSprings(ticker: ManualTicker()), reduceTransparency: reduce)
        #expect(other.fittingSize.width == width, "\(chosen), reduce transparency \(reduce)")
      }
    }
  }

  /// The switch hosted with no window: the thumb placed on the chosen segment's frame without
  /// motion, then, for the switch that names another option, on its way to that segment's frame on
  /// the ticker, in glass and solid.
  @Test func theThumbFollowsTheChosenSegmentsFrame() throws {
    for reduceTransparency in [false, true] {
      let ticker = ManualTicker()
      let springs = EdgeSprings(ticker: ticker)
      let first = try host(
        chosen: "System", springs: springs, reduceTransparency: reduceTransparency)
      let placed = try #require(springs.edges, "the thumb is placed")
      #expect(springs.chosen == 0)
      #expect(!ticker.isRunning, "the first placement doesn't move")
      #expect(placed.width > 30)
      withExtendedLifetime(first) {}
      let second = try host(
        chosen: "Dark", springs: springs, reduceTransparency: reduceTransparency)
      #expect(ticker.isRunning, "a new choice moves the thumb")
      let target = try #require(springs.target)
      #expect(target.leading > placed.trailing, "to the chosen segment, past the first")
      #expect(springs.edges == placed, "from where it was")
      withExtendedLifetime(second) {}
    }
  }
}

/// Every animation, transition and content transition names a token: no source but
/// `Motion.swift` names a spring, a curve, a preset or an endless repeat, and every `.animation(`,
/// `.transition(` and `.contentTransition(` elsewhere names `KeelMotion`.
@Suite struct MotionSources {
  static func sources() throws -> [(name: String, text: String)] {
    let folder = URL(filePath: #filePath).deletingLastPathComponent()
      .appending(path: "../../Sources/KeelDesign").standardizedFileURL
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
      .filter { $0.hasSuffix(".swift") }.sorted()
    return try names.map {
      ($0, try String(contentsOf: folder.appending(path: $0), encoding: .utf8))
    }
  }

  @Test func onlyTheMotionFileNamesASpringOrACurve() throws {
    let forbidden = try NSRegularExpression(
      pattern: [
        #"withAnimation\s*\("#, #"(?<![A-Za-z])Spring\("#, #"\.spring\("#, #"\.easeIn"#,
        #"\.easeOut"#, #"\.linear\("#, #"\.bouncy"#, #"\.snappy"#, #"\.smooth\b"#,
        #"repeatForever"#, #"\.interactiveSpring"#,
      ].joined(separator: "|"))
    let named = try NSRegularExpression(pattern: #"\.(animation|transition|contentTransition)\("#)
    func matches(_ pattern: NSRegularExpression, _ line: String) -> Bool {
      pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
    }
    let sources = try Self.sources()
    #expect(sources.contains { $0.name == "Motion.swift" })
    #expect(sources.count > 5)
    for (name, text) in sources where name != "Motion.swift" {
      for (number, line) in text.components(separatedBy: .newlines).enumerated() {
        #expect(!matches(forbidden, line), "\(name):\(number + 1) names a token: \(line)")
        if matches(named, line) {
          #expect(line.contains("KeelMotion"), "\(name):\(number + 1) names its token: \(line)")
        }
      }
    }
  }
}
