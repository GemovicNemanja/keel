import Foundation
import SwiftUI

/// The times a motion is drawn at, for frame sequences a person looks at before a motion change
/// lands. Nothing here reads a clock: each frame is drawn from numbers, at a spring's progress at
/// that frame's time.
public enum MotionTiming {
  /// Frames a second, as the display draws them.
  public static let rate: Double = 60

  /// The times of a motion's frames at `rate`, from its first frame after the start until
  /// `seconds` have passed, at least one. Throws nothing.
  public static func times(lasting seconds: TimeInterval, rate: Double = rate) -> [TimeInterval] {
    let count = max(Int((seconds * rate).rounded(.up)), 1)
    return (1...count).map { Double($0) / rate }
  }

  /// The times of `spring`'s frames at `rate`, until it has settled. Throws nothing.
  public static func times(_ spring: Spring, rate: Double = rate) -> [TimeInterval] {
    times(lasting: spring.settlingDuration, rate: rate)
  }

  /// `spring`'s progress from 0 to 1, `time` seconds in, which may pass 1 while it overshoots.
  /// Throws nothing.
  public static func progress(_ spring: Spring, at time: TimeInterval) -> Double {
    spring.value(target: 1.0, time: time)
  }

  /// `curve`'s progress `time` seconds into a motion lasting `duration`, from 0 to 1. Throws
  /// nothing.
  public static func progress(
    _ curve: UnitCurve, at time: TimeInterval, lasting duration: TimeInterval
  ) -> Double {
    curve.value(at: duration > 0 ? min(max(time / duration, 0), 1) : 1)
  }
}

/// One motion's frames, in order, written as `frame-000.png` and on into a folder of their own,
/// or only counted when there is no folder to write them to.
@MainActor
public final class MotionClip {
  /// Where the frames are written; nil when they are only counted.
  public let folder: URL?
  /// How many frames the clip holds.
  public private(set) var count = 0

  /// A clip named `name` in `output`, its folder emptied of an earlier run's frames; with no
  /// output, a clip that counts its frames and writes none. Throws when the folder cannot be made.
  public init(_ name: String, in output: URL?) throws {
    folder = output?.appendingPathComponent(name, isDirectory: true)
    if let folder {
      try? FileManager.default.removeItem(at: folder)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
  }

  /// Adds `frame` as the clip's next frame. Throws when it cannot be written.
  public func add(_ frame: Snapshot) throws {
    if let folder {
      let file = folder.appendingPathComponent(String(format: "frame-%03d.png", count))
      try frame.png.write(to: file)
    }
    count += 1
  }

  /// Adds `frame` `frames` times, a still part of the motion. Throws when it cannot be written.
  public func hold(_ frame: Snapshot, frames: Int) throws {
    for _ in 0..<max(frames, 0) { try add(frame) }
  }
}
