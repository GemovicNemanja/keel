import Dispatch
import Testing

@testable import KeelWatch

struct SchedulerTests {
  @Test func aDelayBecomesWholeNanosecondsForDispatch() {
    let interval = DispatchWatchScheduler.interval
    #expect(interval(.zero) == .nanoseconds(0))
    #expect(interval(.milliseconds(-5)) == .nanoseconds(0))
    #expect(interval(.milliseconds(1_500)) == .nanoseconds(1_500_000_000))
    #expect(interval(.nanoseconds(7)) == .nanoseconds(7))
    #expect(interval(.seconds(Int64.max)) == .never)
  }

  @Test func theClockNeverGoesBack() {
    let scheduler = DispatchWatchScheduler()
    let first = scheduler.now()
    #expect(first >= .zero)
    #expect(scheduler.now() >= first)
  }
}
