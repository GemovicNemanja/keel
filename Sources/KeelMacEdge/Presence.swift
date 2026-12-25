import Foundation
import LocalAuthentication
import Synchronization

/// How the person confirmed they are present.
public enum PresenceMethod: Hashable, Sendable {
  /// Touch ID, or another biometry the Mac offers.
  case biometry
  /// The account password, after the person chose it or the Mac offered no usable biometry.
  case password
}

/// The policy a presence step asks LocalAuthentication to evaluate.
public enum PresencePolicy: Hashable, Sendable {
  /// Biometry only (`deviceOwnerAuthenticationWithBiometrics`).
  case biometry
  /// Biometry or the account password (`deviceOwnerAuthentication`).
  case owner

  var policy: LAPolicy {
    self == .biometry ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
  }
}

/// Why a presence step got no confirmation: the policy that failed last and its `LAError` code.
public struct PresenceFailure: Error, Hashable, Sendable {
  /// The policy that failed: biometry, or the password after the fallback.
  public var policy: PresencePolicy
  /// The `LAError.Code` raw value LocalAuthentication gave.
  public var code: Int

  /// The failure of `policy` with `code`.
  public init(policy: PresencePolicy, code: Int) {
    self.policy = policy
    self.code = code
  }

  /// Whether the dialog ended without an answer, the person's, the system's or the app's cancel
  /// or the step's time passing, rather than authentication failing.
  public var isCancellation: Bool { PresenceStep.isCancellation(code) }
}

/// Evaluates one LocalAuthentication policy: `SystemPresenceEvaluator`, or a stand-in in tests,
/// so no test shows the dialog.
@MainActor
public protocol PresenceEvaluating {
  /// Asks the person with `reason` under `policy`, hiding the dialog's password button unless
  /// `allowsPassword`, for at most `timeout`; nil when they confirmed, else the `LAError` code,
  /// `systemCancel` once the time passed.
  func evaluate(
    _ policy: PresencePolicy, reason: String, allowsPassword: Bool, timeout: Duration
  ) async -> Int?
}

/// Asks the person to confirm they are present: biometry first, and the account password when the
/// person chooses the fallback or the Mac offers no usable biometry, unless the app allows biometry
/// alone. The app binds the method to its own decision; this only asks and says how they answered.
public enum PresenceStep {
  /// Whether a biometric failure with `code` leads to the password rather than to a refusal: the
  /// person chose the fallback, or the Mac has no usable biometry. Throws nothing.
  public static func fallsBackToPassword(_ code: Int) -> Bool {
    [
      LAError.Code.userFallback, .biometryNotAvailable, .biometryNotEnrolled, .biometryLockout,
    ].contains { $0.rawValue == code }
  }

  /// Whether an `LAError` code ends the dialog without an answer: the person, the system or the
  /// app cancelled it, or its time passed, which is reported as the system's cancel. Throws
  /// nothing.
  public static func isCancellation(_ code: Int) -> Bool {
    [LAError.Code.userCancel, .systemCancel, .appCancel].contains { $0.rawValue == code }
  }

  /// Asks the person with `reason`, the dialog's line, for at most `timeout` in all, the password's
  /// fallback included, through `evaluator`: biometry, then the password when biometry falls back
  /// to it (`fallsBackToPassword(_:)`) and `allowsPassword`. With the password not allowed, a
  /// failure that would fall back to it ends the step. Never call it from a test that runs
  /// unattended with the system's evaluator. Throws nothing; a failure is the result's.
  @MainActor
  public static func confirm(
    reason: String, timeout: Duration, allowsPassword: Bool,
    evaluator: any PresenceEvaluating = SystemPresenceEvaluator()
  ) async -> Result<PresenceMethod, PresenceFailure> {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: max(timeout, .zero))
    let left = { max(clock.now.duration(to: deadline), .zero) }
    guard
      let code = await evaluator.evaluate(
        .biometry, reason: reason, allowsPassword: allowsPassword, timeout: left())
    else { return .success(.biometry) }
    guard allowsPassword, fallsBackToPassword(code) else {
      return .failure(PresenceFailure(policy: .biometry, code: code))
    }
    guard
      let code = await evaluator.evaluate(
        .owner, reason: reason, allowsPassword: true, timeout: left())
    else { return .success(.password) }
    return .failure(PresenceFailure(policy: .owner, code: code))
  }
}

/// The system's LocalAuthentication dialog. One without an answer when its time passes is
/// invalidated, which ends the evaluation at once, and reported as the system's cancel.
@MainActor
public struct SystemPresenceEvaluator: PresenceEvaluating {
  /// The system's evaluator.
  public init() {}

  /// Shows the dialog and waits for the person, for at most `timeout`. Throws nothing.
  public func evaluate(
    _ policy: PresencePolicy, reason: String, allowsPassword: Bool, timeout: Duration
  ) async -> Int? {
    let context = LAContext()
    // An empty title hides the dialog's password button, which would lead only to a
    // confirmation the app refuses.
    if !allowsPassword { context.localizedFallbackTitle = "" }
    var refusal: NSError?
    guard context.canEvaluatePolicy(policy.policy, error: &refusal) else {
      return refusal?.code ?? LAError.Code.biometryNotAvailable.rawValue
    }
    let reply = ReplyOnce()
    return await withCheckedContinuation { continuation in
      reply.wait(continuation)
      context.evaluatePolicy(policy.policy, localizedReason: reason) { confirmed, error in
        reply.answer(
          confirmed ? nil : (error as NSError?)?.code ?? LAError.Code.authenticationFailed.rawValue)
      }
      Task { @MainActor in
        try? await Task.sleep(for: timeout)
        if reply.answer(LAError.Code.systemCancel.rawValue) { context.invalidate() }
      }
    }
  }
}

/// The one answer an evaluation gives, from its reply or its time passing, whichever comes first.
final class ReplyOnce: Sendable {
  private let waiting = Mutex<CheckedContinuation<Int?, Never>?>(nil)

  func wait(_ continuation: CheckedContinuation<Int?, Never>) {
    waiting.withLock { $0 = continuation }
  }

  /// Resumes the evaluation with `code`; returns whether this was its answer.
  @discardableResult
  func answer(_ code: Int?) -> Bool {
    guard let continuation = waiting.withLock({ slot in slot.take() }) else { return false }
    continuation.resume(returning: code)
    return true
  }
}
