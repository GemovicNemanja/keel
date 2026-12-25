import Foundation
import Synchronization

/// The one place an app's interface reads the time. Every "now" a view or a formatter takes can
/// default to `AppClock.now()`, which is the system's clock unless something pins it, as offscreen
/// snapshots do to the instant their samples were recorded at, so a sample's instants read against
/// their own day and not against the day the images are drawn.
public enum AppClock {
  private static let pin = Mutex<Date?>(nil)

  /// The instant the app treats as now: the pinned instant, or the system's clock. Throws nothing.
  public static func now() -> Date {
    pin.withLock { $0 } ?? Date()
  }

  /// The instant the clock stands at while pinned; nil while it reads the system's clock.
  public static var pinned: Date? {
    pin.withLock { $0 }
  }

  /// Pins the clock at `instant`, or with nil lets it read the system's clock again. Throws
  /// nothing.
  public static func pin(_ instant: Date?) {
    pin.withLock { $0 = instant }
  }

  /// `date` moved by whole days so it stands to `systemNow`'s day as it stands to `now`'s, at the
  /// same time of day in `calendar`. The system's relative date formatters name a day ("Today",
  /// "Yesterday") against the system's own clock and take no other, so this is what they are given
  /// to name the day `now` would. When `now` falls on `systemNow`'s day, `date` comes back as it
  /// is. Throws nothing.
  public static func onSystemDay(
    _ date: Date, relativeTo now: Date, calendar: Calendar = .current, systemNow: Date = Date()
  ) -> Date {
    let shift =
      calendar.dateComponents(
        [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: systemNow)
      ).day ?? 0
    guard shift != 0 else { return date }
    return calendar.date(byAdding: .day, value: shift, to: date) ?? date
  }
}
