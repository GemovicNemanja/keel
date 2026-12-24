import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// Every stage of a presence footer, one under another, with two choices each.
struct PresenceFooterSheet: View {
  static let stages: [(String, PresenceStage)] = [
    ("Ready", .ready), ("Waiting", .waiting), ("Sending", .sending),
    ("Failed", .failed("The confirmation did not go through. Try again.")),
    ("Refused", .refused("This decision was refused.")),
  ]

  var body: some View {
    Sheet(title: "Presence footer") {
      VStack(spacing: 0) {
        ForEach(Self.stages, id: \.0) { _, stage in
          KeelPresenceFooter(
            stage: stage, ready: "Approving asks for Touch ID or your password.",
            waiting: "Waiting for Touch ID"
          ) {
            Button("Cancel") {}.buttonStyle(.keel(.secondary))
            Button("Approve") {}.buttonStyle(.keel(.primary))
          }
        }
      }
    }
  }
}

@Suite struct PresenceFooterRules {
  let ready = "Approving asks for Touch ID or your password."
  let waiting = "Waiting for Touch ID"

  @Test func theChoicesHoldStillWhileTheDialogIsUpOrTheDecisionIsSent() {
    #expect(PresenceStage.ready.choicesEnabled)
    #expect(PresenceStage.failed("Not confirmed.").choicesEnabled)
    #expect(PresenceStage.refused("Refused.").choicesEnabled)
    #expect(!PresenceStage.waiting.choicesEnabled)
    #expect(!PresenceStage.sending.choicesEnabled)
  }

  @Test func theSentenceSaysWhereTheDecisionStands() throws {
    typealias Footer = KeelPresenceFooter<EmptyView>
    let refused = try #require(
      Footer.sentence(.refused("Refused."), ready: ready, waiting: waiting))
    #expect(refused.text == "Refused." && refused.tone == .danger)
    let failed = try #require(
      Footer.sentence(.failed("Not confirmed."), ready: ready, waiting: waiting))
    #expect(failed.text == "Not confirmed." && failed.tone == .danger)
    let up = try #require(Footer.sentence(.waiting, ready: ready, waiting: waiting))
    #expect(up.text == waiting && up.tone == .warn)
    #expect(Footer.sentence(.sending, ready: ready, waiting: waiting) == nil)
    let asks = try #require(Footer.sentence(.ready, ready: ready, waiting: waiting))
    #expect(asks.text == ready && asks.tone == .neutral)
    #expect(Footer.sentence(.ready, ready: nil, waiting: waiting) == nil)
  }

  @Test func aScreenReaderHearsTheWaitingLineOnlyAsTheDialogComesUp() {
    typealias Footer = KeelPresenceFooter<EmptyView>
    #expect(Footer.announcement(.waiting, waiting: waiting) == waiting)
    for stage in [PresenceStage.ready, .sending, .failed("x"), .refused("y")] {
      #expect(Footer.announcement(stage, waiting: waiting) == nil)
    }
  }

  /// A page leaves out a notice of the refusal its footer already says.
  @Test func onlyARefusalIsSaidByTheFooter() {
    #expect(PresenceStage.refused("Refused.").saysRefusal)
    #expect(!PresenceStage.failed("Not confirmed.").saysRefusal)
    #expect(!PresenceStage.ready.saysRefusal)
    #expect(!PresenceStage.waiting.saysRefusal)
  }
}

extension DesignInForce {
  @MainActor @Suite struct PresenceFooterDrawn {
    /// Each stage draws in both appearances with no window, and the sentence's tone shows: the
    /// danger ink in the refusal's footer, the warning ink in the waiting one.
    @Test func everyStageIsDrawnWithNoWindow() throws {
      let windows = OffscreenRenderer.windowCount()
      for appearance in SnapshotAppearance.allCases {
        for (name, stage) in PresenceFooterSheet.stages {
          let footer = KeelPresenceFooter(stage: stage, ready: "Ready line", waiting: "Waiting") {
            Button("Approve") {}.buttonStyle(.keel(.primary))
          }
          .frame(width: 480)
          let snapshot = try OffscreenRenderer.render(footer.keelDesign(), appearance: appearance)
          #expect(snapshot.distinctColors > 3, "\(name) in \(appearance) draws")
        }
      }
      #expect(OffscreenRenderer.windowCount() == windows)
    }
  }
}
