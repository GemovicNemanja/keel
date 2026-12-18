import SwiftUI

/// Path data in the SVG form the canvas writes, as a SwiftUI path on its own grid.
enum GlyphPath {
  /// The path `data` draws: moves, lines, cubic and quadratic curves, arcs and closes, absolute
  /// and relative.
  static func parse(_ data: String) -> Path {
    var reader = Reader(Array(data.utf8))
    var path = Path()
    var current = CGPoint.zero
    var start = CGPoint.zero
    var lastControl: CGPoint?
    var lastQuadratic: CGPoint?
    var command: UInt8 = 0
    while true {
      reader.skipSeparators()
      guard let next = reader.peek() else { break }
      if Reader.isCommand(next) {
        command = next
        reader.advance()
      } else if command == 0 {
        break
      }
      let relative = command >= 97
      func point() -> CGPoint? {
        guard let x = reader.number(), let y = reader.number() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
      }
      var smoothCubic: CGPoint?
      var smoothQuadratic: CGPoint?
      switch command | 0x20 {
      case UInt8(ascii: "m"):
        guard let to = point() else { return path }
        path.move(to: to)
        current = to
        start = to
        // Further pairs after a move are lines.
        command = relative ? UInt8(ascii: "l") : UInt8(ascii: "L")
      case UInt8(ascii: "l"):
        guard let to = point() else { return path }
        path.addLine(to: to)
        current = to
      case UInt8(ascii: "h"):
        guard let x = reader.number() else { return path }
        current = CGPoint(x: relative ? current.x + x : x, y: current.y)
        path.addLine(to: current)
      case UInt8(ascii: "v"):
        guard let y = reader.number() else { return path }
        current = CGPoint(x: current.x, y: relative ? current.y + y : y)
        path.addLine(to: current)
      case UInt8(ascii: "c"):
        guard let first = point(), let second = point(), let to = point() else { return path }
        path.addCurve(to: to, control1: first, control2: second)
        smoothCubic = second
        current = to
      case UInt8(ascii: "s"):
        let first =
          lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
        guard let second = point(), let to = point() else { return path }
        path.addCurve(to: to, control1: first, control2: second)
        smoothCubic = second
        current = to
      case UInt8(ascii: "q"):
        guard let control = point(), let to = point() else { return path }
        path.addQuadCurve(to: to, control: control)
        smoothQuadratic = control
        current = to
      case UInt8(ascii: "t"):
        let control =
          lastQuadratic.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
        guard let to = point() else { return path }
        path.addQuadCurve(to: to, control: control)
        smoothQuadratic = control
        current = to
      case UInt8(ascii: "a"):
        guard let rx = reader.number(), let ry = reader.number(), let rotation = reader.number(),
          let large = reader.flag(), let sweep = reader.flag(), let to = point()
        else { return path }
        addArc(
          to: &path, from: current, to: to, radii: CGSize(width: rx, height: ry),
          rotation: rotation, large: large, sweep: sweep)
        current = to
      case UInt8(ascii: "z"):
        path.closeSubpath()
        current = start
        // A close takes no numbers, so data after it with no command is bad data, which stops
        // the path rather than closing it again for ever.
        command = 0
      default:
        return path
      }
      lastControl = smoothCubic
      lastQuadratic = smoothQuadratic
    }
    return path
  }

  /// An elliptical arc from `from` to `to`, as SVG's endpoint form describes it, drawn as cubic
  /// curves of at most a quarter turn each.
  static func addArc(
    to path: inout Path, from: CGPoint, to: CGPoint, radii: CGSize, rotation: CGFloat, large: Bool,
    sweep: Bool
  ) {
    var rx = abs(radii.width)
    var ry = abs(radii.height)
    guard rx > 0, ry > 0, from != to else {
      path.addLine(to: to)
      return
    }
    let phi = rotation * .pi / 180
    let cosPhi = cos(phi)
    let sinPhi = sin(phi)
    let dx = (from.x - to.x) / 2
    let dy = (from.y - to.y) / 2
    let x1 = cosPhi * dx + sinPhi * dy
    let y1 = -sinPhi * dx + cosPhi * dy
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
    if lambda > 1 {
      rx *= lambda.squareRoot()
      ry *= lambda.squareRoot()
    }
    let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
    var factor = (max(0, numerator) / denominator).squareRoot()
    if large == sweep { factor = -factor }
    let cx1 = factor * rx * y1 / ry
    let cy1 = -factor * ry * x1 / rx
    let cx = cosPhi * cx1 - sinPhi * cy1 + (from.x + to.x) / 2
    let cy = sinPhi * cx1 + cosPhi * cy1 + (from.y + to.y) / 2
    func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
      let sign: CGFloat = ux * vy - uy * vx < 0 ? -1 : 1
      let dot = ux * vx + uy * vy
      let length = (ux * ux + uy * uy).squareRoot() * (vx * vx + vy * vy).squareRoot()
      return sign * acos(max(-1, min(1, dot / length)))
    }
    let theta = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
    var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
    if !sweep, delta > 0 { delta -= 2 * .pi }
    if sweep, delta < 0 { delta += 2 * .pi }
    let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
    let step = delta / CGFloat(segments)
    let kappa = 4.0 / 3.0 * tan(step / 4)
    func point(_ t: CGFloat) -> CGPoint {
      let x = rx * cos(t)
      let y = ry * sin(t)
      return CGPoint(x: cx + cosPhi * x - sinPhi * y, y: cy + sinPhi * x + cosPhi * y)
    }
    func derivative(_ t: CGFloat) -> CGPoint {
      let x = -rx * sin(t)
      let y = ry * cos(t)
      return CGPoint(x: cosPhi * x - sinPhi * y, y: sinPhi * x + cosPhi * y)
    }
    var t = theta
    for _ in 0..<segments {
      let end = t + step
      let p0 = point(t)
      let p3 = point(end)
      let d0 = derivative(t)
      let d3 = derivative(end)
      path.addCurve(
        to: p3,
        control1: CGPoint(x: p0.x + kappa * d0.x, y: p0.y + kappa * d0.y),
        control2: CGPoint(x: p3.x - kappa * d3.x, y: p3.y - kappa * d3.y)
      )
      t = end
    }
  }

  struct Reader {
    let bytes: [UInt8]
    var index = 0

    init(_ bytes: [UInt8]) {
      self.bytes = bytes
    }

    static func isCommand(_ byte: UInt8) -> Bool {
      "MmLlHhVvCcSsQqTtAaZz".utf8.contains(byte)
    }

    func peek() -> UInt8? {
      index < bytes.count ? bytes[index] : nil
    }

    mutating func advance() {
      index += 1
    }

    mutating func skipSeparators() {
      while let byte = peek(), byte == 32 || byte == 44 || byte == 9 || byte == 10 || byte == 13 {
        index += 1
      }
    }

    /// One arc flag, which the canvas may write without a separator after it.
    mutating func flag() -> Bool? {
      skipSeparators()
      guard let byte = peek(), byte == UInt8(ascii: "0") || byte == UInt8(ascii: "1") else {
        return nil
      }
      index += 1
      return byte == UInt8(ascii: "1")
    }

    mutating func number() -> CGFloat? {
      skipSeparators()
      let begin = index
      if let byte = peek(), byte == UInt8(ascii: "-") || byte == UInt8(ascii: "+") { index += 1 }
      var dot = false
      var exponent = false
      while let byte = peek() {
        if byte >= 48 && byte <= 57 {
          index += 1
        } else if byte == UInt8(ascii: "."), !dot, !exponent {
          dot = true
          index += 1
        } else if byte == UInt8(ascii: "e") || byte == UInt8(ascii: "E"), !exponent {
          exponent = true
          index += 1
          if let sign = peek(), sign == UInt8(ascii: "-") || sign == UInt8(ascii: "+") {
            index += 1
          }
        } else {
          break
        }
      }
      guard index > begin, let text = String(bytes: bytes[begin..<index], encoding: .ascii),
        let value = Double(text)
      else {
        index = begin
        return nil
      }
      return CGFloat(value)
    }
  }
}
