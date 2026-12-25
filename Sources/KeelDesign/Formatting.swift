import Foundation

/// Instants and byte counts in the system's words, for a given now, locale, time zone and
/// calendar, so the same instant reads alike in a window, a snapshot and a test. Every word
/// around an instant is the app's; this writes only the instant.
public struct KeelFormatting: Sendable {
  /// How an instant is written.
  public enum Form: String, CaseIterable, Sendable {
    /// The time of day of an instant of today, "10:31"; another day's reads as `dayAndClock`.
    case clock
    /// The time of day alone, "10:31", for a line that already names its day.
    case time
    /// The time of day today, "9:00"; the short weekday within six days of today, "Mon"; and
    /// otherwise `shortDate`.
    case clockOrShortDay
    /// The day: "today" or "tomorrow" where the system names it, the weekday alone within six
    /// days of today, "Sunday", and otherwise the weekday and date, "Saturday, Oct 4".
    case day
    /// The day and the time of day: "tomorrow at 7:00", "Sunday at 9:00" within six days of
    /// today, "Saturday, Oct 4 at 10:00" beyond them.
    case dayAndClock
    /// The date, "Sep 18", with the year when it isn't this year's, "Sep 18, 2025".
    case shortDate
  }

  /// The instant that is now, which says which day is today.
  public var now: Date
  /// The locale every form writes in.
  public var locale: Locale
  /// The calendar days are counted in, in the time zone every form writes in.
  public var calendar: Calendar

  /// Formatting for `now`, in `locale` and `timeZone`, its days counted in `calendar`.
  public init(
    now: Date, locale: Locale, timeZone: TimeZone,
    calendar: Calendar = Calendar(identifier: .gregorian)
  ) {
    self.now = now
    self.locale = locale
    var calendar = calendar
    calendar.timeZone = timeZone
    calendar.locale = locale
    self.calendar = calendar
  }

  /// The instant an RFC 3339 timestamp names, with or without fractional seconds.
  public static func date(fromTimestamp timestamp: String) -> Date? {
    let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    return (try? style.parse(timestamp)) ?? (try? Date.ISO8601FormatStyle().parse(timestamp))
  }

  /// An RFC 3339 timestamp in `form`, capitalized when it `startsSentence`, or the timestamp as
  /// it is when it cannot be read.
  public func string(timestamp: String, _ form: Form, startsSentence: Bool = false) -> String {
    guard let date = Self.date(fromTimestamp: timestamp) else { return timestamp }
    return string(date, form, startsSentence: startsSentence)
  }

  /// `date` in `form`, capitalized when it `startsSentence`.
  public func string(_ date: Date, _ form: Form, startsSentence: Bool = false) -> String {
    switch form {
    case .time: return timeOfDay(date)
    case .clock:
      return days(to: date) == 0
        ? timeOfDay(date) : dayAndClock(date, startsSentence: startsSentence)
    case .clockOrShortDay:
      let days = days(to: date)
      if days == 0 { return timeOfDay(date) }
      if (1...6).contains(abs(days)) {
        return date.formatted(style.weekday(.abbreviated))
      }
      return shortDate(date)
    case .day: return day(date, startsSentence: startsSentence)
    case .dayAndClock: return dayAndClock(date, startsSentence: startsSentence)
    case .shortDate: return shortDate(date)
    }
  }

  /// Whether `date`'s day is named by its date, being further than one day from today, rather
  /// than as today, tomorrow or yesterday.
  public func namesByDate(_ date: Date) -> Bool {
    abs(days(to: date)) > 1
  }

  /// A byte count as the system says it, in `locale`.
  public static func bytes(_ count: UInt64, locale: Locale) -> String {
    Int64(clamping: count).formatted(.byteCount(style: .file).locale(locale))
  }

  /// The days from today to `date`'s day.
  func days(to date: Date) -> Int {
    calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
    ).day ?? Int.max
  }

  /// The system's date and time style in this locale, calendar and time zone.
  private var style: Date.FormatStyle {
    Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
  }

  /// The time of day as every form writes it, in the system's clock: "9:30", or "9:30 AM" on a
  /// 12-hour clock. The day-and-time forms put this same text where the system writes the hour
  /// its own way, "09:30" in some regions, so an instant reads alike wherever it shows.
  func timeOfDay(_ date: Date) -> String {
    date.formatted(
      Date.FormatStyle(
        date: .omitted, time: .shortened, locale: locale, calendar: calendar,
        timeZone: calendar.timeZone))
  }

  /// `text`, with the last `found` in it replaced by `with`; the text as it is without one.
  private func replacing(_ found: String, in text: String, with: String) -> String {
    guard let range = text.range(of: found, options: .backwards) else { return text }
    return text.replacingCharacters(in: range, with: with)
  }

  /// The system's own name for a day within one of today, "today", "tomorrow" or "yesterday";
  /// none for a day further away.
  private func relativeDay(_ date: Date, startsSentence: Bool) -> String? {
    guard !namesByDate(date) else { return nil }
    var named = Date.AnchoredRelativeFormatStyle(
      anchor: calendar.startOfDay(for: date), allowedFields: [.day], presentation: .named,
      unitsStyle: .wide)
    named.locale = locale
    named.calendar = calendar
    named.capitalizationContext = startsSentence ? .beginningOfSentence : .middleOfSentence
    return named.format(calendar.startOfDay(for: now))
  }

  /// The day's name for `date` within six days of today, or none further away: the system's
  /// name within one day, the weekday alone otherwise.
  private func nearDay(_ date: Date, startsSentence: Bool) -> String? {
    if let named = relativeDay(date, startsSentence: startsSentence) { return named }
    guard (2...6).contains(abs(days(to: date))) else { return nil }
    return date.formatted(style.weekday(.wide))
  }

  private func day(_ date: Date, startsSentence: Bool) -> String {
    nearDay(date, startsSentence: startsSentence)
      ?? date.formatted(style.weekday(.wide).month(.abbreviated).day())
  }

  /// The near day's name in the system's words around a date and its time, "Sep 15, 2026 at
  /// 9:30" becoming "today at 9:30", or the weekday, date and time beyond the week.
  private func dayAndClock(_ date: Date, startsSentence: Bool) -> String {
    let systemTime = date.formatted(style.hour().minute())
    if let near = nearDay(date, startsSentence: startsSentence) {
      let full = date.formatted(
        Date.FormatStyle(
          date: .abbreviated, time: .shortened, locale: locale, calendar: calendar,
          timeZone: calendar.timeZone))
      let dateOnly = date.formatted(
        Date.FormatStyle(
          date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
          timeZone: calendar.timeZone))
      let time = date.formatted(
        Date.FormatStyle(
          date: .omitted, time: .shortened, locale: locale, calendar: calendar,
          timeZone: calendar.timeZone))
      guard full.contains(dateOnly) else { return near + " " + timeOfDay(date) }
      return replacing(
        time, in: replacing(dateOnly, in: full, with: near), with: timeOfDay(date))
    }
    return replacing(
      systemTime,
      in: date.formatted(style.weekday(.wide).month(.abbreviated).day().hour().minute()),
      with: timeOfDay(date))
  }

  private func shortDate(_ date: Date) -> String {
    if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
      return date.formatted(style.month(.abbreviated).day())
    }
    return date.formatted(style.month(.abbreviated).day().year())
  }
}
