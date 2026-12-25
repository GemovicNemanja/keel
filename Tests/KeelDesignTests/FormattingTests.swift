import Foundation
import Testing

@testable import KeelDesign

/// Every form, for a pinned now, locale, time zone and calendar.
@Suite struct FormattingForms {
  /// Tuesday, Sep 15 2026, 10:01 in Belgrade, in US English on a 24-hour clock.
  func pinned(_ locale: String = "en_US@rg=jpzzzz") throws -> KeelFormatting {
    let now = try #require(KeelFormatting.date(fromTimestamp: "2026-09-15T08:01:00Z"))
    let zone = try #require(TimeZone(identifier: "Europe/Belgrade"))
    return KeelFormatting(now: now, locale: Locale(identifier: locale), timeZone: zone)
  }

  @Test func timestampsAreReadWithAndWithoutFractions() {
    let withMillis = KeelFormatting.date(fromTimestamp: "2026-09-15T08:01:00.000Z")
    let whole = KeelFormatting.date(fromTimestamp: "2026-09-15T08:01:00Z")
    #expect(withMillis != nil)
    #expect(withMillis == whole)
    #expect(KeelFormatting.date(fromTimestamp: "yesterday") == nil)
  }

  @Test func theRecentFormNamesTimeWeekdayOrDate() throws {
    let format = try pinned()
    let recent = { (stamp: String) in format.string(timestamp: stamp, .clockOrShortDay) }
    #expect(recent("2026-09-15T07:00:00Z") == "9:00")
    #expect(recent("2026-09-14T07:00:00Z") == "Mon", "yesterday")
    #expect(recent("2026-09-11T06:30:00Z") == "Fri")
    #expect(recent("2026-09-09T06:30:00Z") == "Wed", "six days before today")
    #expect(recent("2026-09-08T06:30:00Z") == "Sep 8", "a week before today")
    #expect(recent("2025-09-08T06:30:00Z") == "Sep 8, 2025", "an earlier year")
    #expect(recent("yesterday") == "yesterday", "unreadable text is shown as it is")
  }

  @Test func theDayFormsNameNearDaysAndDateFarOnes() throws {
    let format = try pinned()
    #expect(format.string(timestamp: "2026-09-15T07:30:00Z", .clock) == "9:30")
    #expect(
      format.string(timestamp: "2026-09-11T07:00:00Z", .clock, startsSentence: true)
        == "Friday at 9:00")
    #expect(format.string(timestamp: "2026-09-16T05:00:00Z", .dayAndClock) == "tomorrow at 7:00")
    #expect(
      format.string(timestamp: "2026-09-15T05:00:00Z", .dayAndClock, startsSentence: true)
        == "Today at 7:00")
    #expect(format.string(timestamp: "2026-09-14T05:00:00Z", .day) == "yesterday")
    #expect(format.string(timestamp: "2026-09-20T10:00:00Z", .day) == "Sunday")
    #expect(format.string(timestamp: "2026-10-03T08:00:00Z", .day) == "Saturday, Oct 3")
    #expect(
      format.string(timestamp: "2026-10-03T08:00:00Z", .dayAndClock) == "Saturday, Oct 3 at 10:00")
    #expect(format.string(timestamp: "2026-09-18T08:00:00Z", .shortDate) == "Sep 18")
    #expect(format.string(timestamp: "2025-09-18T08:00:00Z", .shortDate) == "Sep 18, 2025")
    #expect(format.string(timestamp: "2026-09-18T08:00:00Z", .time) == "10:00")
  }

  /// Every form writes an instant's time of day alike, whatever the region's own day-and-time
  /// style writes: "today at 9:30" beside "9:30", never "today at 09:30".
  @Test(arguments: ["en_US", "en_US@rg=jpzzzz", "de_DE", "fr_FR", "en_GB"])
  func everyFormWritesTheTimeOfDayAlike(_ locale: String) throws {
    let format = try pinned(locale)
    for stamp in [
      "2026-09-15T07:30:00Z", "2026-09-16T07:30:00Z", "2026-09-14T07:30:00Z",
      "2026-09-18T07:30:00Z", "2026-10-02T06:30:00Z",
    ] {
      let time = format.string(timestamp: stamp, .time)
      let shown = format.string(timestamp: stamp, .dayAndClock)
      #expect(shown.contains(time), "\(shown) writes \(time) its own way")
      #expect(!shown.contains("2026"), "\(shown) names a near day by its date")
      #expect(format.string(timestamp: stamp, .clock).contains(time))
    }
    let today = "2026-09-15T07:30:00Z"
    #expect(
      format.string(timestamp: today, .dayAndClock).hasSuffix(
        format.string(timestamp: today, .clock)))
  }

  @Test func daysWithinOneOfTodayAreNamedAndOthersByDate() throws {
    let format = try pinned()
    for (stamp, byDate) in [
      ("2026-09-15T21:59:00Z", false), ("2026-09-15T22:01:00Z", false),
      ("2026-09-13T22:01:00Z", false), ("2026-09-13T21:59:00Z", true),
      ("2026-09-17T07:00:00Z", true),
    ] {
      let date = try #require(KeelFormatting.date(fromTimestamp: stamp))
      #expect(format.namesByDate(date) == byDate, "\(stamp)")
    }
  }

  @Test func aByteCountIsTheSystems() {
    #expect(KeelFormatting.bytes(4_096, locale: Locale(identifier: "en_US")) == "4 kB")
    #expect(!KeelFormatting.bytes(.max, locale: Locale(identifier: "en_US")).isEmpty)
  }
}
