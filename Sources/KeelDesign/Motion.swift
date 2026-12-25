import AppKit
import KeelDesignConfig
import QuartzCore
import SwiftUI

// The design's motion (`spec/design/README.md` section 7.5): five tokens, each with its Reduce
// Motion fallback, resolved from the design's `motion.*` values. Every animation, transition and
// content transition in this package names a token here; no other file names a spring, a curve or
// a duration. Springs carry what is interrupted on to its new target with the velocity it had, so
// nothing waits for a motion to end before the person can act. What is never animated (keyboard
// focus, hover, the colours when the appearance flips, a window or the menu panel opening) takes
// `keelStill()` where a change around it animates.

/// What a motion is for (`spec/design/README.md` section 7.5).
public enum KeelMotionToken: CaseIterable, Sendable {
  /// An indicator travelling between options: a segmented switch's selected segment.
  case select
  /// A control or mark changing in place: a knob, a check, a chip, a count.
  case state
  /// Something appearing in place: a question, an editor, a sheet, a page.
  case reveal
  /// Rows inserted or removed, and their siblings closing the gap.
  case list
  /// A button's pressed look.
  case press
}

/// What motion reads from its environment.
struct MotionLook: Equatable {
  var reduceMotion = false
}

/// The settings motion reads fixed for a test or a snapshot; nil keeps the system's.
struct MotionOverrides: Equatable, Sendable {
  var reduceMotion: Bool?
  /// Holds every loader still, so a drawn image never depends on when it was drawn.
  var still = false
}

extension EnvironmentValues {
  @Entry var keelMotionOverrides = MotionOverrides()
}

enum KeelMotion {
  /// The rate a selection's edges are stepped at, which the display may lower.
  static let selectRate: Double = 120
  /// A selection has settled once both edges are this close to their targets, in points, and
  /// slower than `settledSpeed` points a second.
  static let settledDistance: CGFloat = 0.25
  static let settledSpeed: CGFloat = 4

  static func spring(_ spring: DesignSpring) -> Spring {
    Spring(duration: spring.duration, bounce: spring.bounce)
  }

  /// The animation `token` takes: its spring, or its Reduce Motion fallback. A selection's own
  /// travel runs on `EdgeSprings`; `select` here is its fade.
  static func animation(_ token: KeelMotionToken, _ motion: MotionTokens, _ look: MotionLook)
    -> Animation
  {
    let reduced = look.reduceMotion
    switch token {
    case .select:
      return reduced ? .easeInOut(duration: motion.fade) : .spring(spring(motion.selectBack))
    case .state:
      return reduced ? .easeInOut(duration: motion.fade) : .spring(spring(motion.state))
    case .reveal:
      return reduced ? .easeOut(duration: motion.fade) : .spring(spring(motion.revealIn))
    case .list:
      return reduced ? .easeInOut(duration: motion.fade) : .spring(spring(motion.list))
    case .press:
      // Opacity is not motion: Reduce Motion keeps it.
      return .easeOut(duration: motion.pressRelease)
    }
  }

  /// The animation of what `token` takes away: quicker than its entrance for a reveal.
  static func exit(_ token: KeelMotionToken, _ motion: MotionTokens, _ look: MotionLook)
    -> Animation
  {
    guard token == .reveal else { return animation(token, motion, look) }
    return look.reduceMotion
      ? .easeIn(duration: motion.fadeOut) : .spring(spring(motion.revealOut))
  }

  /// The tooltip card's fade, in or out.
  static func tooltip(shown: Bool, _ motion: MotionTokens) -> Animation {
    shown ? .easeOut(duration: motion.tooltipIn) : .easeIn(duration: motion.tooltipOut)
  }

  /// The tooltip card's way in and out: a fade, quicker out, never a move.
  static func tooltipTransition(_ motion: MotionTokens) -> AnyTransition {
    .asymmetric(
      insertion: .opacity.animation(tooltip(shown: true, motion)),
      removal: .opacity.animation(tooltip(shown: false, motion)))
  }

  /// A page: the new one fades in, the last one leaves at once, so the two never share a frame.
  static var pageTransition: AnyTransition { .asymmetric(insertion: .opacity, removal: .identity) }

  /// How far a view `token` brings in travels to its place: a reveal drops, a row rises.
  static func distance(_ token: KeelMotionToken, _ motion: MotionTokens) -> CGFloat {
    switch token {
    case .reveal: motion.drop
    case .list: motion.rise
    case .select, .state, .press: 0
    }
  }

  /// How a view `token` brings in arrives and leaves, coming from `edge`: a revealed view fades in
  /// moved `drop` from it and fades out; an inserted row fades in moved `rise` from it and fades
  /// out; with Reduce Motion each only fades. A change of state crossfades.
  static func transition(
    _ token: KeelMotionToken, _ motion: MotionTokens, _ look: MotionLook,
    from edge: VerticalEdge = .top
  ) -> AnyTransition {
    switch token {
    case .reveal, .list:
      let distance = distance(token, motion)
      let arrives: AnyTransition =
        look.reduceMotion
        ? .opacity
        : .modifier(
          active: Arrival(progress: 0, distance: distance, edge: edge),
          identity: Arrival(progress: 1, distance: distance, edge: edge))
      return .asymmetric(
        insertion: arrives.animation(animation(token, motion, look)),
        removal: .opacity.animation(exit(token, motion, look)))
    case .select, .state, .press:
      return .opacity
    }
  }

  /// Whether a moving edge has settled on its target.
  static func settled(_ value: CGFloat, velocity: CGFloat, target: CGFloat) -> Bool {
    abs(value - target) < settledDistance && abs(velocity) < settledSpeed
  }

  /// Whether a loader holds still: under Reduce Motion, and while a test or snapshot holds it.
  static func spinIsStill(_ look: MotionLook, _ overrides: MotionOverrides) -> Bool {
    look.reduceMotion || overrides.still
  }

  /// A loader's angle, in degrees, `time` seconds into its turns of `period` seconds each.
  static func spinAngle(at time: TimeInterval, period: TimeInterval) -> Double {
    guard period > 0 else { return 0 }
    let turn = time.truncatingRemainder(dividingBy: period) / period
    return 360 * (turn < 0 ? turn + 1 : turn)
  }
}

/// How far an arriving view is along its way in, from nothing at `progress` 0 to in place at 1:
/// its opacity, and its offset from `edge`. Transitions interpolate it.
struct Arrival: ViewModifier {
  let progress: Double
  let distance: CGFloat
  let edge: VerticalEdge

  func body(content: Content) -> some View {
    let away = distance * CGFloat(1 - progress)
    content
      .opacity(progress)
      .offset(y: edge == .top ? -away : away)
  }
}

/// Reads motion's environment and the design's motion tokens.
struct MotionReader<Content: View>: View {
  @ViewBuilder let content: (MotionLook, MotionTokens) -> Content
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.keelMotionOverrides) private var overrides
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    content(MotionLook(reduceMotion: overrides.reduceMotion ?? reduceMotion), tokens.motion)
  }
}

private struct Animates<Value: Equatable>: ViewModifier {
  let token: KeelMotionToken
  let value: Value

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content.animation(KeelMotion.animation(token, motion, look), value: value)
    }
  }
}

private struct Transitions: ViewModifier {
  let token: KeelMotionToken
  let edge: VerticalEdge

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content.transition(KeelMotion.transition(token, motion, look, from: edge))
    }
  }
}

private struct Shown: ViewModifier {
  let shown: Bool
  let token: KeelMotionToken

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content.animation(KeelMotion.animation(token, motion, look)) {
        $0.opacity(shown ? 1 : 0)
      }
    }
  }
}

private struct Crossfade<Value: Hashable>: ViewModifier {
  let value: Value

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      ZStack {
        content
          .id(value)
          .transition(.opacity)
      }
      .animation(KeelMotion.animation(.state, motion, look), value: value)
    }
  }
}

private struct Page<Key: Hashable>: ViewModifier {
  let key: Key

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content
        .id(key)
        .transition(KeelMotion.pageTransition)
        .animation(KeelMotion.animation(.reveal, motion, look), value: key)
    }
  }
}

private struct Number<Value: Equatable>: ViewModifier {
  let value: Value

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content
        .contentTransition(look.reduceMotion ? .opacity : .numericText())
        .animation(KeelMotion.animation(.state, motion, look), value: value)
    }
  }
}

private struct Pressed: ViewModifier {
  let pressed: Bool

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      content.animation(pressed ? nil : KeelMotion.animation(.press, motion, look)) {
        $0.opacity(pressed ? motion.pressedOpacity : 1)
      }
    }
  }
}

private struct Spinning: ViewModifier {
  @Environment(\.keelMotionOverrides) private var overrides

  func body(content: Content) -> some View {
    MotionReader { look, motion in
      let still = KeelMotion.spinIsStill(look, overrides)
      TimelineView(.animation(minimumInterval: nil, paused: still)) { context in
        content.rotationEffect(
          .degrees(
            still
              ? 0
              : KeelMotion.spinAngle(
                at: context.date.timeIntervalSinceReferenceDate, period: motion.spinPeriod)))
      }
    }
  }
}

extension View {
  /// Animates every change under this view that comes with a change of `value` on `token`'s
  /// spring, or its Reduce Motion fallback: a leaf, or a list whose rows come and go.
  public func keelAnimates<Value: Equatable>(_ token: KeelMotionToken, value: Value)
    -> some View
  {
    modifier(Animates(token: token, value: value))
  }

  /// Brings this view in and out as `token` does, coming from `edge`: a `reveal` drops in, a
  /// `list` row rises in, each fading out quicker; any other token crossfades. Whatever inserts
  /// or removes it animates with `keelAnimates(_:value:)`.
  public func keelTransition(_ token: KeelMotionToken, from edge: VerticalEdge = .top)
    -> some View
  {
    modifier(Transitions(token: token, edge: edge))
  }

  /// Shows this view while `shown`, its opacity alone fading on `token`, so colours that flip at
  /// the same moment change at once.
  public func keelShown(_ shown: Bool, _ token: KeelMotionToken = .state) -> some View {
    modifier(Shown(shown: shown, token: token))
  }

  /// Crossfades this view's content on `state` when `value` changes.
  public func keelCrossfade<Value: Hashable>(_ value: Value) -> some View {
    modifier(Crossfade(value: value))
  }

  /// A page keyed by `key`: a new page fades in on `reveal` where the last one was, which leaves
  /// at once, so the two never share a frame.
  public func keelPage<Key: Hashable>(_ key: Key) -> some View {
    modifier(Page(key: key))
  }

  /// Rolls this text's changed digits on `state` when `value` changes, or crossfades it with
  /// Reduce Motion.
  public func keelNumber<Value: Equatable>(_ value: Value) -> some View {
    modifier(Number(value: value))
  }

  /// A button's pressed look while `pressed`: it dims at once and eases back on `press`.
  public func keelPressed(_ pressed: Bool) -> some View {
    modifier(Pressed(pressed: pressed))
  }

  /// Turns this view once every `motion.spin-period`, linear, while it is shown; still under
  /// Reduce Motion.
  public func keelSpinning() -> some View {
    modifier(Spinning())
  }

  /// Never animated, whatever changes around it: keyboard focus, hover, a running time.
  public func keelStill() -> some View {
    transaction { $0.animation = nil }
  }
}

// MARK: The ticker

/// What steps a motion Keel drives itself: the display's refresh, or a stand-in in a test.
@MainActor
protocol MotionTicking: AnyObject {
  var isRunning: Bool { get }
  /// Calls `tick` about `rate` times a second until `stop()`, in place of any earlier `tick`, with
  /// the time, in seconds on the media clock, at which what it puts will be on screen.
  func start(rate: Double, _ tick: @escaping @MainActor (TimeInterval) -> Void)
  func stop()
}

/// The display link of the screen `screen` names, asked for `rate` ticks a second and allowed up
/// to the display's own rate, so each tick goes up on one of its refreshes. With no screen, a timer
/// on the main run loop in every mode stands in. It runs only while something moves.
@MainActor
final class DisplayTicker: NSObject, MotionTicking {
  private let screen: @MainActor () -> NSScreen?
  private var link: CADisplayLink?
  private var timer: Timer?
  private var tick: (@MainActor (TimeInterval) -> Void)?

  init(screen: @escaping @MainActor () -> NSScreen? = { NSApp?.keyWindow?.screen ?? NSScreen.main })
  {
    self.screen = screen
  }

  var isRunning: Bool { link != nil || timer != nil }

  func start(rate: Double, _ tick: @escaping @MainActor (TimeInterval) -> Void) {
    stop()
    self.tick = tick
    if let screen = screen() {
      let link = screen.displayLink(target: self, selector: #selector(step(_:)))
      let wanted = Float(rate)
      let most = max(wanted, Float(screen.maximumFramesPerSecond))
      link.preferredFrameRateRange = CAFrameRateRange(
        minimum: wanted, maximum: most, preferred: wanted)
      link.add(to: .main, forMode: .common)
      self.link = link
    } else {
      let timer = Timer(timeInterval: 1 / rate, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick?(CACurrentMediaTime()) }
      }
      RunLoop.main.add(timer, forMode: .common)
      self.timer = timer
    }
  }

  @objc private func step(_ link: CADisplayLink) {
    tick?(link.targetTimestamp)
  }

  func stop() {
    link?.invalidate()
    link = nil
    timer?.invalidate()
    timer = nil
    tick = nil
  }
}

// MARK: The selection's two edges

/// A selected segment as two edges, each a position and a velocity on a spring of its own: the
/// edge in the direction of travel on `motion.select-front`, the other on `motion.select-back`, so
/// the segment stretches toward where it goes and settles as its back edge catches up. A new target
/// mid-flight carries each edge on from where it is at the speed it has. Placed without motion the
/// first time, when the segments move for any other reason than a new choice, and under Reduce
/// Motion, where the switch fades instead; it ticks only while an edge moves.
@MainActor
final class EdgeSprings: ObservableObject {
  /// A selection's leading and trailing x.
  struct Edges: Equatable {
    var leading: CGFloat
    var trailing: CGFloat

    var center: CGFloat { (leading + trailing) / 2 }
    var width: CGFloat { trailing - leading }
  }

  /// Where the edges are now, none before the first placement.
  @Published private(set) var edges: Edges?
  /// Each edge's velocity, in points a second.
  private(set) var velocity = Edges(leading: 0, trailing: 0)
  /// Where the edges are going.
  private(set) var target: Edges?
  /// The option the edges go to.
  private(set) var chosen: Int?
  /// Each edge's spring for the current move, set before its first tick.
  private(set) var springs = (leading: Spring(), trailing: Spring())
  /// The ticker's last time, none before a move's first tick.
  private var last: TimeInterval?
  private let ticker: MotionTicking

  init(ticker: MotionTicking? = nil) {
    // The display ticker belongs to the main actor, so it is made here, not as a default argument.
    self.ticker = ticker ?? DisplayTicker()
  }

  /// Whether the edges are moving: the ticker steps them.
  var isMoving: Bool { ticker.isRunning }

  /// The springs for a move from `edges` toward `target`: the front spring on the edge that leads
  /// the way, the back spring on the other.
  static func springs(from edges: Edges, to target: Edges, _ motion: MotionTokens) -> (
    leading: Spring, trailing: Spring
  ) {
    let front = KeelMotion.spring(motion.selectFront)
    let back = KeelMotion.spring(motion.selectBack)
    return target.center >= edges.center ? (back, front) : (front, back)
  }

  /// Follows option `chosen` at `target`: a new choice moves the edges there on their springs,
  /// unless `reduceMotion`; the first placement, the same choice at a frame that moved, and every
  /// choice under Reduce Motion put them there at once.
  func follow(_ target: Edges, chosen: Int, reduceMotion: Bool, _ motion: MotionTokens) {
    let moves = self.chosen != nil && self.chosen != chosen && edges != nil && !reduceMotion
    self.chosen = chosen
    guard moves, let edges else {
      // A move under way to the same place goes on; only a target that moved is jumped to.
      if self.target != target { jump(to: target) }
      return
    }
    guard target != self.target else { return }
    springs = Self.springs(from: edges, to: target, motion)
    self.target = target
    if !ticker.isRunning {
      last = nil
      ticker.start(rate: KeelMotion.selectRate) { [weak self] time in self?.step(at: time) }
    }
  }

  /// Puts both edges on `target` at rest, with no motion.
  func jump(to target: Edges) {
    ticker.stop()
    last = nil
    self.target = target
    velocity = Edges(leading: 0, trailing: 0)
    edges = target
  }

  /// One tick: each edge moved along its spring by the time since the last tick, and held at its
  /// target once both have settled.
  func step(at time: TimeInterval) {
    guard var position = edges, let target else {
      ticker.stop()
      return
    }
    let delta = last.map { max(time - $0, 0) } ?? 1 / KeelMotion.selectRate
    last = time
    var leadingSpeed = velocity.leading
    var trailingSpeed = velocity.trailing
    springs.leading.update(
      value: &position.leading, velocity: &leadingSpeed, target: target.leading, deltaTime: delta)
    springs.trailing.update(
      value: &position.trailing, velocity: &trailingSpeed, target: target.trailing,
      deltaTime: delta)
    velocity = Edges(leading: leadingSpeed, trailing: trailingSpeed)
    if KeelMotion.settled(position.leading, velocity: leadingSpeed, target: target.leading),
      KeelMotion.settled(position.trailing, velocity: trailingSpeed, target: target.trailing)
    {
      jump(to: target)
    } else {
      edges = position
    }
  }
}
