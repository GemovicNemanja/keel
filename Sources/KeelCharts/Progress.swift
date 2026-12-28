import KeelDesign
import KeelDesignConfig
import SwiftUI

/// Which way a goal points.
public enum KeelGoalKind: Sendable, Hashable {
  /// A value to reach: the fill grows toward the goal.
  case atLeast
  /// A limit to stay at or under: the fill is what is used of it. Past the limit the track
  /// spans what is used, breaks at the limit's tick, and fills on past it in the warning tone.
  case atMost
}

/// Where a goal's fill and its pace tick fall along a track, as fractions of it.
struct GoalProgress: Equatable {
  /// How much of the track is filled, 0 to 1.
  let fill: Double
  /// Where the pace tick sits, 0 to 1, when there is a pace.
  let pace: Double?
  /// Whether a limit is passed.
  let over: Bool
  /// Where the limit falls along a track that spans the value, 0 to 1, once a limit is passed.
  let limit: Double?

  init(value: Double, goal: Double, pace: Double?, kind: KeelGoalKind) {
    let fraction = { (amount: Double) in goal > 0 ? min(max(amount / goal, 0), 1) : 0 }
    over = kind == .atMost && value > goal
    fill = over ? 1 : fraction(value)
    let limit = over ? (goal > 0 ? min(goal / value, 1) : 0) : nil
    self.limit = limit
    // Past a limit the track spans the value, so the pace shrinks with the limit.
    self.pace = pace.map { fraction($0) * (limit ?? 1) }
  }

  /// The limit's place along a track `length` long, kept far enough from the end that the part
  /// past it stays `least` long, and the cut either side of it `cut` wide.
  func limitAt(length: CGFloat, least: CGFloat, cut: CGFloat) -> CGFloat? {
    limit.map { min(max(length * $0, 0), max(length - least - cut / 2, 0)) }
  }
}

/// A goal as a track: the value filled in the hue toward the goal's tick at the end, and, when the
/// app gives one, an ink tick where the value should be by now. An "at most" goal fills with what
/// is used; once over the limit the track spans what is used, the hue up to the limit's tick, a
/// cut there, and the warning tone past it, so going over shows by shape whatever the two colours
/// are. The app's words say what is left. VoiceOver reads the app's title and summary sentence.
public struct KeelGoalBar: View {
  let progress: GoalProgress
  let hue: DataHue
  let title: String
  let summary: String
  @Environment(\.keelTokens) private var tokens

  /// A track for `value` toward `goal`, with a pace tick at `pace` when given, in `hue`.
  public init(
    value: Double, goal: Double, kind: KeelGoalKind = .atLeast, pace: Double? = nil,
    hue: DataHue, title: String, summary: String
  ) {
    progress = GoalProgress(value: value, goal: goal, pace: pace, kind: kind)
    self.hue = hue
    self.title = title
    self.summary = summary
  }

  /// The track, its fill and its ticks.
  public var body: some View {
    let track = tokens.space.s6
    let tick = CGSize(width: tokens.space.s2, height: tokens.space.s12)
    let cut = tokens.space.s6
    GeometryReader { geometry in
      let width = geometry.size.width
      let limit = progress.limitAt(length: width, least: track * 2, cut: cut)
      // The hue runs to the cut before a passed limit, or to the value; the goal's tick stands at
      // the limit or at the end.
      let under =
        limit.map { $0 - cut / 2 } ?? max(width * progress.fill, progress.fill > 0 ? track : 0)
      let goal =
        limit.map { min(max($0 - tick.width / 2, 0), width - tick.width) } ?? width - tick.width
      ZStack(alignment: .leading) {
        Capsule().fill(Color(tokens.data.empty)).frame(height: track)
        Capsule().fill(tokens.hue(hue)).frame(width: under >= track ? under : 0, height: track)
        if let limit {
          Capsule().fill(Color(tokens.color.warn))
            .frame(width: max(width - limit - cut / 2, track), height: track)
            .offset(x: min(limit + cut / 2, width - track))
        }
        Capsule().fill(Color(tokens.data.goal))
          .frame(width: tick.width, height: tick.height).offset(x: goal)
        if let pace = progress.pace {
          Capsule().fill(Color(tokens.color.ink))
            .frame(width: tick.width, height: tick.height)
            .offset(x: min(max(width * pace - tick.width / 2, 0), width - tick.width))
        }
      }
      .frame(height: tick.height)
    }
    .frame(height: tick.height)
    .keelAnimates(.state, value: progress)
    .figureAccessibility(title: title, summary: summary)
  }
}

/// A goal as a ring: the value's arc in the hue from the top, clockwise, over an empty track, an
/// ink tick across the ring where the value should be by now, and the app's value and caption in
/// its middle. Once over an "at most" limit the ring spans what is used: the hue up to a tick at
/// the limit, a cut there, and the warning tone past it, cut again before the top. The ring is
/// `diameter` points across. VoiceOver reads the app's title and summary.
public struct KeelGoalRing: View {
  let progress: GoalProgress
  let hue: DataHue
  let diameter: CGFloat
  let value: String
  let caption: String
  let title: String
  let summary: String
  @Environment(\.keelTokens) private var tokens

  /// A ring `diameter` across for `value` toward `goal`, showing the words `valueText` over
  /// `caption`, with a pace tick at `pace` when given.
  public init(
    value: Double, goal: Double, kind: KeelGoalKind = .atLeast, pace: Double? = nil,
    hue: DataHue, diameter: CGFloat, valueText: String, caption: String, title: String,
    summary: String
  ) {
    progress = GoalProgress(value: value, goal: goal, pace: pace, kind: kind)
    self.hue = hue
    self.diameter = diameter
    self.value = valueText
    self.caption = caption
    self.title = title
    self.summary = summary
  }

  /// The ring, its arc, its pace tick and the words in its middle.
  public var body: some View {
    let stroke = tokens.space.s6
    let inset = tokens.space.s2 + stroke / 2
    let radius = diameter / 2 - inset
    let round = max(2 * .pi * radius, 1)
    // A cut in points, as a fraction of the way round, with room for both round caps.
    let cut = (tokens.space.s6 + stroke) / round
    let limit = progress.limitAt(length: 1, least: cut + 2 * stroke / round, cut: cut)
    ZStack {
      Circle().inset(by: inset)
        .stroke(Color(tokens.data.empty), lineWidth: stroke)
      arc(
        to: limit.map { $0 - cut / 2 } ?? progress.fill, stroke: stroke, inset: inset,
        in: tokens.hue(hue))
      if let limit {
        arc(
          from: limit + cut / 2, to: 1 - cut, stroke: stroke, inset: inset,
          in: Color(tokens.color.warn))
        PaceTick(fraction: limit, radius: radius, reach: inset)
          .stroke(
            Color(tokens.data.goal),
            style: StrokeStyle(lineWidth: ChartStroke.mark, lineCap: .round))
      }
      if let pace = progress.pace {
        PaceTick(fraction: pace, radius: diameter / 2 - inset, reach: inset)
          .stroke(
            Color(tokens.color.ink),
            style: StrokeStyle(lineWidth: ChartStroke.mark, lineCap: .round))
      }
      VStack(spacing: 0) {
        Text(verbatim: value).keelType(
          .metric, weight: .semibold, lineHeight: tokens.type.lineHeight.tight
        )
        .tracking(tokens.type.tracking.title)
        .monospacedDigit()
        .foregroundStyle(Color(tokens.color.ink))
        Text(verbatim: caption).keelType(.section, lineHeight: tokens.type.lineHeight.standard)
          .monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
      }
    }
    .frame(width: diameter, height: diameter)
    .keelAnimates(.state, value: progress)
    .figureAccessibility(title: title, summary: summary)
  }

  /// The ring's arc from `start` to `end` of the way round from the top, clockwise.
  func arc(
    from start: Double = 0, to end: Double, stroke: CGFloat, inset: CGFloat, in color: Color
  ) -> some View {
    Circle().inset(by: inset)
      .trim(from: start, to: max(end, start))
      .stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
      .rotationEffect(.degrees(-90))
  }
}

/// A short line across a ring at `fraction` of the way round from the top, clockwise, reaching
/// `reach` points either side of the ring's middle line.
struct PaceTick: Shape {
  let fraction: Double
  let radius: CGFloat
  let reach: CGFloat

  func path(in rect: CGRect) -> Path {
    let angle = (fraction * 360 - 90) * .pi / 180
    let centre = CGPoint(x: rect.midX, y: rect.midY)
    let point = { (distance: CGFloat) in
      CGPoint(x: centre.x + distance * cos(angle), y: centre.y + distance * sin(angle))
    }
    var path = Path()
    path.move(to: point(radius - reach))
    path.addLine(to: point(radius + reach))
    return path
  }
}
