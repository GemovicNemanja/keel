import Testing

@testable import KeelWatch

struct DebounceTests {
  private func ms(_ value: Int64) -> Duration { .milliseconds(value) }

  @Test func theStandardGathersAnEditorsSave() {
    #expect(Debounce.standard == Debounce(quiet: .milliseconds(300), longest: .seconds(2)))
  }

  @Test func aBurstIsDueAfterItsQuietPeriodOrItsLongestGathering() {
    let debounce = Debounce.standard
    #expect(debounce.remaining(first: ms(1_000), last: ms(1_000), now: ms(1_000)) == ms(300))
    #expect(debounce.remaining(first: ms(1_000), last: ms(1_000), now: ms(1_299)) == ms(1))
    #expect(debounce.remaining(first: ms(1_000), last: ms(1_000), now: ms(1_300)) == nil)
    // Each change starts the quiet period again, up to the longest gathering.
    #expect(debounce.remaining(first: ms(1_000), last: ms(2_500), now: ms(2_600)) == ms(200))
    #expect(debounce.remaining(first: ms(1_000), last: ms(2_900), now: ms(2_950)) == ms(50))
    #expect(debounce.remaining(first: ms(1_000), last: ms(2_999), now: ms(3_000)) == nil)
    let late = Duration.seconds(Int64.max)
    #expect(debounce.remaining(first: late, last: late, now: late + ms(300)) == nil)
  }

  @Test func changesCoalesceIntoOneReconcileThatWatchesAgainWhenAnyAsked() {
    var pending = Pending()
    #expect(pending.remaining(.standard, now: .zero) == nil)
    #expect(pending.take() == nil, "nothing waits")
    for at in [10, 20, 30] as [Int64] {
      pending.mark(Due(rearm: false, scope: .everything), at: ms(at))
    }
    #expect(pending.remaining(.standard, now: ms(40)) == ms(290))
    pending.mark(Due(rearm: true, scope: .everything), at: ms(50))
    pending.mark(Due(rearm: false, scope: .everything), at: ms(60))
    #expect(pending.remaining(.standard, now: ms(360)) == nil)
    #expect(pending.take() == Due(rearm: true, scope: .everything))
    #expect(pending.take() == nil, "taken once")
    pending.mark(Due(rearm: false, scope: .everything), at: ms(70))
    #expect(pending.remaining(.standard, now: ms(70)) == ms(300), "a new burst starts afresh")
    #expect(pending.take() == Due(rearm: false, scope: .everything))
  }

  @Test func namedFoldersGatherUntilAnythingAsksForEverything() {
    var pending = Pending()
    pending.mark(Due(rearm: false, scope: below("/r/a")), at: ms(10))
    pending.mark(Due(rearm: false, scope: below("/r/b", "/r/a")), at: ms(20))
    #expect(pending.take() == Due(rearm: false, scope: below("/r/a", "/r/b")))
    // Lost events, a moved path or a wake read everything, whichever comes first.
    pending.mark(Due(rearm: false, scope: below("/r/a")), at: ms(30))
    pending.mark(Due(rearm: false, scope: .everything), at: ms(40))
    pending.mark(Due(rearm: false, scope: below("/r/b")), at: ms(50))
    #expect(pending.take() == Due(rearm: false, scope: .everything))
  }
}
