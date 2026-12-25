import AppKit
import LocalAuthentication
import SwiftUI
import Testing

@testable import KeelMacEdge

struct PasteboardTests {
  /// What a person copies lands exactly as given, replacing what the pasteboard held.
  @MainActor @Test func copiedTextIsExactlyWhatWasGiven() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.setString("before", forType: .string)
    let text = "line one\n\tline two \u{2019}quoted\u{2019} \\u{1b} [redacted]\n"
    #expect(Pasteboard.copy(text, to: pasteboard))
    #expect(pasteboard.string(forType: .string) == text)
    #expect(pasteboard.pasteboardItems?.count == 1)
  }
}

/// The app's setting for the menu bar extra.
@MainActor
final class Setting {
  var shown = true
}

/// Records the launch and the URLs instead of acting on them.
@MainActor
final class RecordingDelegate: AppLaunchDelegate {
  var launches: [Bool] = []
  var opened: [URL] = []
  override func launched(atLogin: Bool) { launches.append(atLogin) }
  override func open(_ url: URL) { opened.append(url) }
}

@MainActor
struct AppLaunchTests {
  /// A launch with no Apple event being handled, as in a test, is no login launch; URLs go on in
  /// order, exactly as they arrived.
  @Test func theDelegateReportsTheLaunchAndHandsOnEachURL() throws {
    let delegate = RecordingDelegate()
    delegate.applicationDidFinishLaunching(
      Notification(name: NSApplication.didFinishLaunchingNotification))
    #expect(delegate.launches == [false])
    let first = try #require(URL(string: "example-app://open?item=a%20b"))
    let second = try #require(URL(string: "example-app://menu"))
    delegate.application(NSApplication.shared, open: [first, second])
    #expect(delegate.opened == [first, second])
    #expect(delegate.opened.first?.absoluteString == "example-app://open?item=a%20b")
  }

  @Test func onlyLSUIElementMakesAnAccessory() {
    #expect(LaunchEvent.isAccessory(["LSUIElement": true]))
    #expect(LaunchEvent.isAccessory(["LSUIElement": "1"]))
    #expect(LaunchEvent.isAccessory(["LSUIElement": "YES"]))
    #expect(LaunchEvent.isAccessory(["LSUIElement": NSNumber(value: 1)]))
    #expect(!LaunchEvent.isAccessory(["LSUIElement": false]))
    #expect(!LaunchEvent.isAccessory(["LSUIElement": "0"]))
    #expect(!LaunchEvent.isAccessory(["LSBackgroundOnly": true]))
    #expect(!LaunchEvent.isAccessory(nil))
  }

  /// Arguments that ask for nothing leave the app to open, and the command sees them as given.
  @Test func argumentsThatAskForNothingOpenTheApp() {
    var seen: [String] = []
    LaunchEvent.runCommandInstead(["/path/to/app", "-flag", "value"]) { arguments in
      seen = arguments
      return nil
    }
    #expect(seen == ["/path/to/app", "-flag", "value"])
  }

  /// The menu bar extra is where the app's state puts it; removing it from the menu bar changes
  /// nothing.
  @Test func theMenuBarExtraFollowsTheAppsState() {
    let setting = Setting()
    let inserted = LaunchEvent.menuBarInsertion { setting.shown }
    #expect(inserted.wrappedValue)
    inserted.wrappedValue = false
    #expect(inserted.wrappedValue, "the person's removal changes nothing")
    setting.shown = false
    #expect(!inserted.wrappedValue)
  }
}

/// Answers each policy from a script and records what it was asked, showing no dialog.
@MainActor
final class ScriptedEvaluator: PresenceEvaluating {
  var answers: [PresencePolicy: Int?]
  var asked: [(policy: PresencePolicy, password: Bool, timeout: Duration)] = []

  init(_ answers: [PresencePolicy: Int?]) { self.answers = answers }

  func evaluate(
    _ policy: PresencePolicy, reason: String, allowsPassword: Bool, timeout: Duration
  ) async -> Int? {
    asked.append((policy, allowsPassword, timeout))
    return answers[policy] ?? nil
  }
}

@MainActor
struct PresenceStepTests {
  static let fallbacks: [LAError.Code] = [
    .userFallback, .biometryNotAvailable, .biometryNotEnrolled, .biometryLockout,
  ]
  static let others: [LAError.Code] = [.userCancel, .systemCancel, .authenticationFailed]

  @Test func biometryThatConfirmsIsTheAnswer() async {
    let evaluator = ScriptedEvaluator([.biometry: nil])
    let answer = await PresenceStep.confirm(
      reason: "Confirm the change", timeout: .seconds(30), allowsPassword: true,
      evaluator: evaluator)
    #expect(answer == .success(.biometry))
    #expect(evaluator.asked.map(\.policy) == [.biometry])
    #expect(evaluator.asked.first?.password == true)
    #expect((evaluator.asked.first?.timeout ?? .zero) <= .seconds(30))
    #expect((evaluator.asked.first?.timeout ?? .zero) > .seconds(29))
  }

  /// With the password allowed, only a failure that falls back to it asks for it, within what is
  /// left of the same bound.
  @Test func thePasswordFollowsBiometryOnlyWhenAllowed() async {
    for code in Self.fallbacks {
      let evaluator = ScriptedEvaluator([.biometry: code.rawValue, .owner: nil])
      let answer = await PresenceStep.confirm(
        reason: "Confirm", timeout: .seconds(30), allowsPassword: true, evaluator: evaluator)
      #expect(answer == .success(.password))
      #expect(evaluator.asked.map(\.policy) == [.biometry, .owner])
      #expect(evaluator.asked[1].timeout <= evaluator.asked[0].timeout)

      let alone = ScriptedEvaluator([.biometry: code.rawValue, .owner: nil])
      let refused = await PresenceStep.confirm(
        reason: "Confirm", timeout: .seconds(30), allowsPassword: false, evaluator: alone)
      #expect(refused == .failure(PresenceFailure(policy: .biometry, code: code.rawValue)))
      #expect(alone.asked.map(\.policy) == [.biometry])
      #expect(alone.asked.first?.password == false, "the dialog hides its password button")
    }
    for code in Self.others {
      let evaluator = ScriptedEvaluator([.biometry: code.rawValue, .owner: nil])
      let answer = await PresenceStep.confirm(
        reason: "Confirm", timeout: .seconds(30), allowsPassword: true, evaluator: evaluator)
      #expect(answer == .failure(PresenceFailure(policy: .biometry, code: code.rawValue)))
      #expect(evaluator.asked.count == 1)
    }
  }

  @Test func aPasswordThatFailsIsThePasswordsFailure() async {
    let evaluator = ScriptedEvaluator([
      .biometry: LAError.Code.userFallback.rawValue,
      .owner: LAError.Code.authenticationFailed.rawValue,
    ])
    let answer = await PresenceStep.confirm(
      reason: "Confirm", timeout: .seconds(5), allowsPassword: true, evaluator: evaluator)
    #expect(
      answer
        == .failure(
          PresenceFailure(policy: .owner, code: LAError.Code.authenticationFailed.rawValue)))
    #expect(
      !PresenceFailure(policy: .owner, code: LAError.Code.authenticationFailed.rawValue)
        .isCancellation)
  }

  /// A step with no time left still asks once, with no time, and a negative bound is none.
  @Test func noTimeIsNoTime() async {
    let evaluator = ScriptedEvaluator([.biometry: LAError.Code.systemCancel.rawValue])
    let answer = await PresenceStep.confirm(
      reason: "Confirm", timeout: .seconds(-3), allowsPassword: true, evaluator: evaluator)
    #expect(evaluator.asked.first?.timeout == .zero)
    #expect((try? answer.get()) == nil)
  }

  @Test func cancelsAreCancellationsAndFailuresAreNot() {
    for code in [LAError.Code.userCancel, .systemCancel, .appCancel] {
      #expect(PresenceStep.isCancellation(code.rawValue))
      #expect(PresenceFailure(policy: .biometry, code: code.rawValue).isCancellation)
      #expect(PresenceFailure(policy: .owner, code: code.rawValue).isCancellation)
      #expect(!PresenceStep.fallsBackToPassword(code.rawValue))
    }
    for code in [LAError.Code.authenticationFailed, .passcodeNotSet, .userFallback] {
      #expect(!PresenceStep.isCancellation(code.rawValue))
    }
    for code in Self.fallbacks { #expect(PresenceStep.fallsBackToPassword(code.rawValue)) }
    #expect(!PresenceStep.fallsBackToPassword(LAError.Code.authenticationFailed.rawValue))
  }

  /// An evaluation answers once: whichever of its reply and its time comes first.
  @Test func anEvaluationAnswersOnce() async {
    let reply = ReplyOnce()
    #expect(!reply.answer(nil), "nothing waits yet")
    let code = await withCheckedContinuation { continuation in
      reply.wait(continuation)
      #expect(reply.answer(LAError.Code.systemCancel.rawValue))
      #expect(!reply.answer(nil), "the late reply reaches no one")
    }
    #expect(code == LAError.Code.systemCancel.rawValue)
  }
}
