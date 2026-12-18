import Testing

@testable import KeelMacEdge

/// A login item that records each call and registers nothing with the system. A registration or
/// unregistration it accepts changes its status as macOS would.
@MainActor
final class StandInLoginItem: LoginItemService {
  var current: LoginItemStatus
  var refusal: LoginItemError?
  var calls: [String] = []

  init(_ status: LoginItemStatus) { current = status }

  var status: LoginItemStatus {
    calls.append("status")
    return current
  }

  func register() throws(LoginItemError) {
    calls.append("register")
    if let refusal { throw refusal }
    current = .enabled
  }

  func unregister() throws(LoginItemError) {
    calls.append("unregister")
    if let refusal { throw refusal }
    current = .notRegistered
  }
}

@MainActor
struct LoginItemTests {
  private let refused = LoginItemError(domain: "SMAppServiceErrorDomain", code: 1)

  private func keeper(_ item: StandInLoginItem, _ placement: Placement = .installed)
    -> LoginItemKeeper
  {
    LoginItemKeeper(service: item, placement: placement)
  }

  @Test func atLaunchAnItemOutOfStepIsBroughtInStepOnce() {
    for status in [LoginItemStatus.notRegistered, .notFound] {
      let item = StandInLoginItem(status)
      let keeper = keeper(item)
      #expect(keeper.follow(true) == LoginItemStep(action: .register, error: nil), "\(status)")
      #expect(keeper.status == .enabled)
      #expect(keeper.follow(true) == nil)
      #expect(item.calls == ["status", "register", "status"])
    }
    let item = StandInLoginItem(.enabled)
    let keeper = keeper(item)
    #expect(keeper.follow(false) == LoginItemStep(action: .unregister, error: nil))
    #expect(keeper.status == .notRegistered)
    #expect(keeper.follow(false) == nil)
  }

  @Test func anItemInStepSwitchedOffOrUnknownAsksForNothing() {
    for (wanted, status) in [
      (true, LoginItemStatus.enabled), (true, .requiresApproval), (false, .notRegistered),
      (false, .notFound), (true, .unknown), (false, .unknown),
    ] {
      let item = StandInLoginItem(status)
      let keeper = keeper(item)
      for _ in 0..<3 { #expect(keeper.follow(wanted) == nil, "\(wanted) \(status)") }
      #expect(item.calls == ["status"], "the status is read once: \(wanted) \(status)")
    }
  }

  @Test func anItemThePersonSwitchedOffIsNeverSwitchedBackOn() {
    let item = StandInLoginItem(.requiresApproval)
    let keeper = keeper(item)
    #expect(keeper.follow(true) == nil)
    #expect(!item.calls.contains("register"))
    // Turning the setting off unregisters it, and on again registers it afresh.
    #expect(keeper.follow(false)?.action == .unregister)
    #expect(keeper.follow(true)?.action == .register)
  }

  @Test func aChangedSettingBringsTheItemInStepAgainEitherWay() {
    let item = StandInLoginItem(.enabled)
    let keeper = keeper(item)
    #expect(keeper.follow(true) == nil)
    #expect(keeper.follow(false)?.action == .unregister)
    #expect(keeper.follow(false) == nil, "in step, nothing more")
    #expect(keeper.follow(true)?.action == .register)
    #expect(item.calls == ["status", "unregister", "status", "register", "status"])
  }

  @Test func aRefusedRegistrationIsNotRepeatedUntilTheSettingChanges() {
    let item = StandInLoginItem(.notRegistered)
    item.refusal = refused
    let keeper = keeper(item)
    #expect(keeper.follow(true) == LoginItemStep(action: .register, error: refused))
    #expect(keeper.refusal == refused)
    for _ in 0..<3 { #expect(keeper.follow(true) == nil) }
    #expect(item.calls.filter { $0 == "register" }.count == 1)

    #expect(keeper.follow(false) == nil, "the setting and the item agree")
    #expect(keeper.refusal == refused, "kept until a step is asked again")
    item.refusal = nil
    #expect(keeper.follow(true) == LoginItemStep(action: .register, error: nil))
    #expect(keeper.refusal == nil)
  }

  @Test func aRefusedUnregistrationIsReportedAndNotRepeated() {
    let item = StandInLoginItem(.enabled)
    item.refusal = refused
    let keeper = keeper(item)
    #expect(keeper.follow(false) == LoginItemStep(action: .unregister, error: refused))
    #expect(keeper.refusal == nil, "only a registration's refusal is kept")
    #expect(keeper.follow(false) == nil)
    #expect(item.calls.filter { $0 == "unregister" }.count == 1)
  }

  @Test func aCopyThatIsNotInstalledNeverTouchesTheItem() {
    for placement in [
      Placement.build(bundle: "/tmp/build/Example.app"),
      .elsewhere(bundle: "/tmp/Downloads/Example.app"),
    ] {
      for status in [LoginItemStatus.notRegistered, .enabled, .notFound] {
        let item = StandInLoginItem(status)
        let keeper = keeper(item, placement)
        #expect(keeper.follow(true) == nil)
        #expect(keeper.follow(false) == nil)
        #expect(item.calls.isEmpty, "not even a status read: \(placement) \(status)")
        #expect(keeper.status == nil)
      }
    }
  }

  @Test func statusesNameWhetherTheItemIsRegistered() {
    #expect(LoginItemStatus.enabled.isRegistered == true)
    #expect(LoginItemStatus.requiresApproval.isRegistered == true)
    #expect(LoginItemStatus.notRegistered.isRegistered == false)
    #expect(LoginItemStatus.notFound.isRegistered == false)
    #expect(LoginItemStatus.unknown.isRegistered == nil)
  }
}
