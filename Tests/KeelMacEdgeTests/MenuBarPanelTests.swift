import AppKit
import Testing

@testable import KeelMacEdge

/// A panel that records its closing, so no window is made.
@MainActor
final class StandInPanel: MenuBarPanelClosing {
  var isVisible: Bool
  var closed = 0
  init(visible: Bool) { isVisible = visible }
  func close() {
    closed += 1
    isVisible = false
  }
}

/// A status item as the panel's opener sees it: one whose menu bar offers the session ask, as
/// from macOS 27, or one that only has its button, as before it.
@MainActor
final class StandInOpener: MenuBarPanelOpening {
  let asks: Bool
  var asked = 0
  var clicks = 0
  init(asks: Bool) { self.asks = asks }
  func askForPanel() -> Bool {
    guard asks else { return false }
    asked += 1
    return true
  }
  func pressButton() { clicks += 1 }
}

/// Holds the steps `lookAgain` schedules until a test runs them, so no time passes.
@MainActor
final class StandInSchedule {
  var steps: [@MainActor () -> Void] = []
  func schedule(_ step: @escaping @MainActor () -> Void) { steps.append(step) }
  func runNext() {
    guard !steps.isEmpty else { return }
    steps.removeFirst()()
  }
}

@MainActor @Suite(.serialized) struct MenuBarPanelSteps {
  @Test func aTestPutsNothingInTheMenuBar() {
    #expect(MenuBarPanel.statusItems().isEmpty)
    #expect(MenuBarPanel.openers(of: []).isEmpty)
  }

  @Test func theShortcutTogglesThePanelAndTheLinkOnlyOpensIt() {
    let opener = StandInOpener(asks: true)

    // Hidden: the shortcut asks the menu bar for the panel, as a click does, and looks again
    // until it shows.
    let hidden = StandInPanel(visible: false)
    #expect(MenuBarPanel.toggle(hidden, statusItems: [], openers: [opener]))
    #expect(opener.asked == 1)
    #expect(hidden.closed == 0)

    // Showing: the shortcut closes it and asks for nothing.
    let showing = StandInPanel(visible: true)
    #expect(!MenuBarPanel.toggle(showing, statusItems: [], openers: [opener]))
    #expect(showing.closed == 1)
    #expect(opener.asked == 1)

    // The link asks for a hidden panel and leaves a showing one open.
    #expect(MenuBarPanel.open(StandInPanel(visible: false), statusItems: [], openers: [opener]))
    #expect(opener.asked == 2)
    let open = StandInPanel(visible: true)
    #expect(!MenuBarPanel.open(open, statusItems: [], openers: [opener]))
    #expect(opener.asked == 2)
    #expect(open.closed == 0)

    // With no panel yet, the first press asks for it; with no status item yet, as just after a
    // link started the app, nothing is asked and it looks again.
    #expect(MenuBarPanel.toggle(nil, statusItems: [], openers: [opener]))
    #expect(opener.asked == 3)
    #expect(MenuBarPanel.toggle(nil, statusItems: [], openers: []))
    #expect(MenuBarPanel.open(nil, statusItems: [], openers: []))
    #expect(opener.clicks == 0, "a status item the menu bar asks for is never pressed")
  }

  @Test func withoutTheSessionAskTheButtonIsPressedOnce() {
    // Before macOS 27 a press of the button opens the panel, and a second press would close it,
    // so the step presses once and doesn't look again.
    let opener = StandInOpener(asks: false)
    #expect(!MenuBarPanel.open(StandInPanel(visible: false), statusItems: [], openers: [opener]))
    #expect(opener.clicks == 1)
    #expect(!MenuBarPanel.toggle(nil, statusItems: [], openers: [opener]))
    #expect(opener.clicks == 2)
    #expect(!MenuBarPanel.open(StandInPanel(visible: true), statusItems: [], openers: [opener]))
    #expect(opener.clicks == 2)
    #expect(opener.asked == 0)
  }

  /// Closing closes the panel the menu is drawn in, once, when no status item presents it
  /// through a session; a panel that isn't showing, or none, closes nothing.
  @Test func closingClosesTheShownPanelOnce() {
    let panel = StandInPanel(visible: true)
    MenuBarPanel.shown = panel
    defer { MenuBarPanel.shown = nil }
    MenuBarPanel.close()
    #expect(panel.closed == 1)
    MenuBarPanel.close(panel, statusItems: [])
    #expect(panel.closed == 1, "a panel that isn't showing is left alone")
    MenuBarPanel.close(nil, statusItems: [])
    #expect(panel.closed == 1, "no panel, nothing closes")
    #expect(!MenuBarPanel.isShowing(panel, statusItems: []))
    #expect(!MenuBarPanel.isShowing(nil, statusItems: []))
  }

  /// A row that opens a window closes the menu only after the window came forward.
  @Test func theMenuClosesAfterTheWindowComesForward() {
    let panel = StandInPanel(visible: true)
    MenuBarPanel.shown = panel
    defer { MenuBarPanel.shown = nil }
    var order: [String] = []
    MenuBarPanel.close {
      #expect(
        panel.closed == 0, "the panel still holds the keyboard while the window comes forward")
      order.append("forward")
    }
    order.append(panel.closed == 1 ? "closed" : "open")
    #expect(order == ["forward", "closed"])
  }

  /// A step that asks again is taken again on each scheduled turn while the panel doesn't show,
  /// `attempts` steps in all, and the report hears whether it showed.
  @Test func openingLooksAgainUntilThePanelShowsOrTheStepsRunOut() {
    let schedule = StandInSchedule()
    let opener = StandInOpener(asks: true)
    let panel = StandInPanel(visible: false)
    var reports: [Bool] = []
    MenuBarPanel.lookAgain(
      MenuBarPanel.open(panel, statusItems: [], openers: [opener]), attempts: 3,
      report: { reports.append($0) }, schedule: schedule.schedule, panel: { panel },
      items: { [] }, openers: { _ in [opener] })
    #expect(opener.asked == 1)
    #expect(schedule.steps.count == 1)
    schedule.runNext()
    #expect(opener.asked == 2, "the panel didn't show, so the menu bar is asked again")
    panel.isVisible = true
    schedule.runNext()
    #expect(opener.asked == 2)
    #expect(reports == [true], "the panel showed")
    #expect(schedule.steps.isEmpty)

    // A menu bar that never presents the panel: the steps run out and the report says so.
    let never = StandInOpener(asks: true)
    let hidden = StandInPanel(visible: false)
    MenuBarPanel.lookAgain(
      MenuBarPanel.open(hidden, statusItems: [], openers: [never]), attempts: 3,
      report: { reports.append($0) }, schedule: schedule.schedule, panel: { hidden },
      items: { [] }, openers: { _ in [never] })
    while !schedule.steps.isEmpty { schedule.runNext() }
    #expect(never.asked == 3, "three steps in all")
    #expect(reports == [true, false])

    // A step that doesn't ask again schedules nothing and reports nothing.
    MenuBarPanel.lookAgain(
      false, attempts: 3, report: { reports.append($0) }, schedule: schedule.schedule)
    #expect(schedule.steps.isEmpty)
    #expect(reports == [true, false])
  }

  /// A global shortcut that toggles the menu is a follower whose press calls `toggle()`: the
  /// press closes the panel that shows.
  @Test func theMenusShortcutTogglesThePanel() throws {
    let panel = StandInPanel(visible: true)
    MenuBarPanel.shown = panel
    defer { MenuBarPanel.shown = nil }
    let registrar = StandInRegistrar()
    let follower = HotKeyFollower(registrar: registrar) { MenuBarPanel.toggle(attempts: 1) }
    #expect(
      follower.follow(HotKey(key: .letter("o"), modifiers: [.option, .command])) == .registered)
    let press = try #require(registrar.pressed)
    press()
    #expect(panel.closed == 1)
  }

  /// The real steps on this process, which has no status item: opening and toggling ask nothing
  /// and schedule a look again that finds no panel, and closing closes nothing.
  @Test func theAppsOwnStepsTouchNothingWithoutAStatusItem() {
    MenuBarPanel.shown = nil
    MenuBarPanel.close()
    MenuBarPanel.open(attempts: 1)
    MenuBarPanel.toggle(attempts: 1)
    #expect(MenuBarPanel.statusItems().isEmpty)
  }
}
