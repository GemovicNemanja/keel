import SwiftUI

/// Where a decision the person confirms with their presence, Touch ID or the password, stands.
public enum PresenceStage: Hashable, Sendable {
  /// Nothing asked yet: the choices can be pressed.
  case ready
  /// The system's dialog is up, waiting for the person.
  case waiting
  /// The person answered and the decision is on its way.
  case sending
  /// The confirmation failed, with the app's sentence saying why.
  case failed(String)
  /// The decision was refused, with the app's sentence saying why.
  case refused(String)

  /// Whether the page's choices can be pressed: not while the dialog is up or the decision is on
  /// its way, so what goes out is what the page showed.
  public var choicesEnabled: Bool {
    switch self {
    case .ready, .failed, .refused: true
    case .waiting, .sending: false
    }
  }

  /// Whether the footer says a refusal, so a page that would also show the refusal as a notice
  /// leaves the notice out rather than saying it twice.
  public var saysRefusal: Bool {
    if case .refused = self { return true }
    return false
  }
}

/// A decision page's footer while a presence confirmation is part of it: one sentence saying where
/// the decision stands and the page's choices at its end. The sentence is the refusal's or the
/// failure's in the danger tone, the waiting line in the warning tone while the dialog is up,
/// nothing while the decision is on its way, and otherwise the ready line, what pressing asks. The
/// choices are off while the dialog is up or the decision is on its way, with a spinner before
/// them while it is. A screen reader is told the waiting line once each time the dialog comes up.
public struct KeelPresenceFooter<Choices: View>: View {
  let stage: PresenceStage
  let ready: String?
  let waiting: String
  let choices: Choices

  /// A footer at `stage`, saying `ready` while nothing is asked, or nothing when nil, and
  /// `waiting` while the dialog is up, with `choices`, the page's buttons, at its end.
  public init(
    stage: PresenceStage, ready: String?, waiting: String,
    @ViewBuilder choices: () -> Choices
  ) {
    self.stage = stage
    self.ready = ready
    self.waiting = waiting
    self.choices = choices()
  }

  /// The sentence and its tone at `stage`; nil while the decision is on its way, or while nothing
  /// is asked and there is no ready line.
  nonisolated public static func sentence(_ stage: PresenceStage, ready: String?, waiting: String)
    -> (text: String, tone: StatusTone)?
  {
    switch stage {
    case .refused(let message), .failed(let message): (message, .danger)
    case .waiting: (waiting, .warn)
    case .sending: nil
    case .ready: ready.map { ($0, .neutral) }
    }
  }

  /// What a screen reader is told as the dialog comes up: the waiting line, and nothing at any
  /// other stage.
  nonisolated public static func announcement(_ stage: PresenceStage, waiting: String) -> String? {
    stage == .waiting ? waiting : nil
  }

  /// The sentence, the spinner and the choices.
  public var body: some View {
    let announcement = Self.announcement(stage, waiting: waiting)
    KeelFooter {
      if let sentence = Self.sentence(stage, ready: ready, waiting: waiting) {
        KeelStatusLine(sentence.text, tone: sentence.tone)
      }
    } trailing: {
      if stage == .sending {
        ProgressView().controlSize(.small)
      }
      choices.disabled(!stage.choicesEnabled)
    }
    .task(id: announcement) {
      if let announcement {
        AccessibilityNotification.Announcement(announcement).post()
      }
    }
  }
}
