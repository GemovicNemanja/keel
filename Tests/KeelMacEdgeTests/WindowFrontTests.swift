import AppKit
import Testing

@testable import KeelMacEdge

/// A window as the follower brings it forward, noting each step beside the app's activation.
@MainActor
final class StandInWindow: RaisableWindow, KeyableWindow {
  var steps: [String]
  var isVisible: Bool
  var canBecomeKey: Bool
  var level: NSWindow.Level = .normal

  init(steps: [String] = [], visible: Bool = true, canBecomeKey: Bool = true) {
    self.steps = steps
    self.isVisible = visible
    self.canBecomeKey = canBecomeKey
  }

  func makeKeyAndOrderFront(_ sender: Any?) {
    steps.append("key")
  }

  func orderFrontRegardless() {
    steps.append("front")
  }
}

/// Raising, re-keying and lifting across a system dialog, on stand-in windows: nothing is ordered
/// and the app is never activated.
@MainActor
struct WindowFrontTests {
  private let surfaces = ["first", "second", "third"].map { WindowSurface(key: $0) }

  /// A window takes the keyboard exactly when the snapshot raises it, whether it is new or open; one
  /// the app opens by itself comes forward quietly, and one the snapshot only updates stays put.
  @Test func aWindowTakesTheKeyboardOnlyWhenTheSnapshotRaisesIt() {
    let surface = surfaces[0]
    let raised = ["first", "third"]
    #expect(WindowFollower.arrival(of: surface, isNew: true, raised: raised) == .withKeyboard)
    #expect(WindowFollower.arrival(of: surface, isNew: false, raised: raised) == .withKeyboard)
    #expect(WindowFollower.arrival(of: surface, isNew: true, raised: ["second"]) == .quietly)
    #expect(WindowFollower.arrival(of: surface, isNew: false, raised: []) == .unmoved)
  }

  /// A dialog took the keyboard from the window whose button asked for it; the answer's snapshot
  /// raises that open window, which the app activates for and makes key again, while the other
  /// open windows stay where they are. A window the app opens by itself never activates it.
  @Test func theWindowThatAskedForADialogTakesTheKeyboardBackOnTheAnswer() {
    let raised = ["second"]
    for surface in surfaces {
      let window = StandInWindow()
      WindowFollower.bringForward(
        window, WindowFollower.arrival(of: surface, isNew: false, raised: raised),
        activate: { window.steps.append("activate") }, front: WindowFront())
      if raised.contains(surface.key) {
        #expect(window.steps == ["activate", "key"], "\(surface.key) comes back with the keyboard")
      } else {
        #expect(window.steps == [], "\(surface.key) stays where it is")
      }
    }
    let quiet = StandInWindow()
    WindowFollower.bringForward(
      quiet, .quietly, activate: { quiet.steps.append("activate") }, front: WindowFront())
    #expect(quiet.steps == ["front"])
  }

  /// macOS finishes activating the app only after the raise, ordering its windows as AppKit picks:
  /// the window the person was in comes to the front with the keyboard again then, once, and no
  /// other window does. A raise while the app is already active holds nothing, and a window
  /// closed before the activation completes stays closed.
  @Test func theRaisedWindowStaysInFrontOnceTheActivationCompletes() {
    let front = WindowFront()
    let deciding = StandInWindow()
    let other = StandInWindow()
    WindowFollower.bringForward(
      deciding, .withKeyboard, activate: { deciding.steps.append("activate") },
      isActive: { false }, front: front)
    WindowFollower.bringForward(other, .unmoved, activate: {}, isActive: { false }, front: front)
    #expect(deciding.steps == ["activate", "key"])
    front.appBecameActive()
    #expect(deciding.steps == ["activate", "key", "key"], "back over the window AppKit picked")
    #expect(other.steps == [])
    front.appBecameActive()
    #expect(deciding.steps == ["activate", "key", "key"], "a later activation moves nothing")

    let already = StandInWindow()
    WindowFollower.bringForward(
      already, .withKeyboard, activate: {}, isActive: { true }, front: front)
    front.appBecameActive()
    #expect(already.steps == ["key"], "an active app's raise holds nothing")

    let closed = StandInWindow()
    WindowFollower.bringForward(
      closed, .withKeyboard, activate: {}, isActive: { false }, front: front)
    closed.isVisible = false
    front.appBecameActive()
    #expect(closed.steps == ["key"], "a window closed meanwhile stays closed")
  }

  /// When a system dialog goes, macOS makes the app that was active before active again, and its
  /// windows came over the window whose press showed the dialog until the answer's raise brought
  /// it back. It stays above other apps while the dialog is up, and goes back to its level only
  /// once the answer's raise has made the app active; no other window moves.
  @Test func theWindowThatAskedForADialogStaysInPlaceThroughIt() {
    let front = WindowFront()
    let asking = StandInWindow()
    let other = StandInWindow()
    front.lift([asking])
    #expect(asking.level == .floating, "above the app macOS hands the keyboard to")
    #expect(other.level == .normal)
    WindowFollower.bringForward(
      asking, .withKeyboard, activate: { asking.steps.append("activate") },
      isActive: { false }, front: front)
    front.answered()
    #expect(asking.level == .floating, "it stays up until the activation completes")
    front.appBecameActive()
    #expect(asking.steps == ["activate", "key", "key"])
    #expect(asking.level == .normal, "back at its level, in front of the app it was over")
    front.appBecameActive()
    #expect(asking.level == .normal)
    #expect(other.level == .normal)
    #expect(other.steps == [])

    // An answer whose snapshot raises nothing, or a raise while the app is still active, as a
    // dialog that failed before it showed: back at once.
    let unraised = StandInWindow()
    front.lift([unraised])
    front.answered()
    #expect(unraised.level == .normal)
    let failed = StandInWindow()
    front.lift([failed])
    WindowFollower.bringForward(
      failed, .withKeyboard, activate: {}, isActive: { true }, front: front)
    front.answered()
    #expect(failed.level == .normal)

    // A page that opens and asks by itself: the activation its opening asked for may complete
    // while the dialog is still up, which leaves the window above the others.
    let page = StandInWindow()
    WindowFollower.bringForward(
      page, .withKeyboard, activate: {}, isActive: { false }, front: front)
    front.lift([page])
    front.appBecameActive()
    #expect(page.level == .floating, "the dialog is still up")
    WindowFollower.bringForward(
      page, .withKeyboard, activate: {}, isActive: { false }, front: front)
    front.answered()
    front.appBecameActive()
    #expect(page.level == .normal)

    // A second dialog asked while the first is up: the window stays up until both answered.
    let twice = StandInWindow()
    front.lift([twice])
    front.lift([twice])
    front.answered()
    #expect(twice.level == .floating)
    front.answered()
    #expect(twice.level == .normal)
    front.answered()
    #expect(twice.level == .normal, "an answer with no dialog up changes nothing")
  }

  /// A lifted window keeps the level it had, whatever it was, and comes back to it.
  @Test func aLiftedWindowGoesBackToItsOwnLevel() {
    let front = WindowFront()
    let high = StandInWindow()
    high.level = .modalPanel
    front.lift([high])
    #expect(high.level == .floating)
    front.answered()
    #expect(high.level == .modalPanel)
  }

  /// The window a dialog's wait keeps above other apps: the one its snapshot brought forward with
  /// the keyboard; otherwise the one the press was in, while it shows; otherwise the frontmost of
  /// the app's windows showing.
  @Test func theDialogsWaitKeepsTheWindowThePressWasIn() {
    let front = StandInWindow()
    let pressed = StandInWindow()
    let page = StandInWindow()
    let hidden = StandInWindow(visible: false)
    let ordered: [RaisableWindow] = [hidden, front, pressed]
    func names(_ windows: [RaisableWindow]) -> [String] {
      windows.map { window in
        [(front, "front"), (pressed, "pressed"), (page, "page"), (hidden, "hidden")]
          .first { $0.0 === window }?.1 ?? "?"
      }
    }
    let asking = WindowFollower.asking(raised:origin:ordered:)
    #expect(names(asking([page], pressed, ordered)) == ["page"])
    #expect(names(asking([], pressed, ordered)) == ["pressed"])
    #expect(names(asking([], hidden, ordered)) == ["front"])
    #expect(names(asking([], page, ordered)) == ["front"], "not one of the open windows")
    #expect(names(asking([], nil, ordered)) == ["front"])
    #expect(names(asking([], nil, [hidden])) == [])
  }

  /// When a window opened over another closes while it holds the keyboard, the frontmost window
  /// still showing that can take the keyboard takes it; one hidden or unable to take it is passed
  /// over, and with none nothing is made key.
  @Test func theWindowUnderOneThatClosedTakesTheKeyboard() {
    let hidden = StandInWindow(visible: false)
    let unable = StandInWindow(canBecomeKey: false)
    let under = StandInWindow()
    let behind = StandInWindow()
    #expect(WindowFollower.nextKey([hidden, unable, under, behind]) === under)
    #expect(WindowFollower.nextKey([hidden, unable]) == nil)
    #expect(WindowFollower.nextKey([]) == nil)
  }
}
