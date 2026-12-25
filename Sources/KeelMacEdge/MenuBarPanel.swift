import AppKit

/// What closes the menu bar's panel: the panel itself, an `NSWindow`, or a stand-in in tests.
@MainActor
public protocol MenuBarPanelClosing: AnyObject {
  /// Whether the panel shows.
  var isVisible: Bool { get }
  /// Closes the panel.
  func close()
}

extension NSWindow: MenuBarPanelClosing {}

/// What opens the menu bar's panel the way the menu bar does, so the menu bar extra keeps the
/// panel's state: the extra's status item, or a stand-in in tests.
@MainActor
public protocol MenuBarPanelOpening: AnyObject {
  /// Asks the menu bar to present the panel through its session, as a click on the icon does
  /// from macOS 27; false, asking nothing, where the status item has no such ask.
  func askForPanel() -> Bool
  /// Presses the status item's button as a click does, which opens the panel before macOS 27.
  func pressButton()
}

extension NSStatusItem: MenuBarPanelOpening {
  /// Asks for the panel's session where the status item offers the ask.
  public func askForPanel() -> Bool {
    guard responds(to: MenuBarPanel.Selectors.request) else { return false }
    _ = perform(MenuBarPanel.Selectors.request)
    return true
  }

  /// Clicks the status item's button.
  public func pressButton() {
    button?.performClick(nil)
  }
}

/// Opens, closes and toggles the panel a SwiftUI menu bar extra in its window style presents, the
/// way the menu bar itself does, so the icon's next click still does what it should: for a row
/// that opened a window, for a global shortcut (a `HotKeyFollower` whose press calls `toggle()`),
/// and for a link that asks for the menu. The app hands it the panel its menu is drawn in.
@MainActor
public enum MenuBarPanel {
  /// The panel the app's menu is drawn in, which the app sets as its menu moves into it.
  public static weak var shown: (any MenuBarPanelClosing)?

  /// The menu bar's own selectors, which AppKit answers without declaring them: the status item a
  /// status bar window holds, and from macOS 27 the session a window-style menu bar extra
  /// presents its panel through, that session's cancel, and the status item's ask for one.
  enum Selectors {
    static let statusItem = NSSelectorFromString("statusItem")
    static let session = NSSelectorFromString("expandedInterfaceSession")
    static let cancel = NSSelectorFromString("cancel")
    static let request = NSSelectorFromString("_requestExpandedInterfaceSession")
  }

  /// How many steps `open(attempts:report:)` and `toggle(attempts:report:)` take by default, a
  /// tenth of a second apart.
  public static let defaultAttempts = 20

  /// Runs `bringForward`, which brings the window a menu row opened forward, then closes the
  /// panel: the panel holds the keyboard while the app is not active, and macOS activates the
  /// app for the new window only while it does.
  public static func close(afterBringingForward bringForward: () -> Void) {
    bringForward()
    close()
  }

  /// Closes `shown` the way the menu bar does: from macOS 27 by cancelling the session its status
  /// item presents it through, which ends the panel; before that by closing the panel and turning
  /// the status item's button off, which SwiftUI reads as the panel's state. Hiding the panel
  /// alone would leave the menu bar holding it open, and the next click would only close it. A
  /// panel that isn't showing is left alone.
  public static func close() {
    close(shown, statusItems: statusItems())
  }

  /// Closes `panel` as `close()` does, with `statusItems` as the app's.
  public static func close(_ panel: (any MenuBarPanelClosing)?, statusItems: [NSStatusItem]) {
    if let session = statusItems.lazy.compactMap(session(of:)).first {
      session.perform(Selectors.cancel)
      return
    }
    guard let panel, panel.isVisible else { return }
    panel.close()
    for item in statusItems {
      item.button?.state = .off
    }
  }

  /// Whether the panel shows: a status item presents it through a session (from macOS 27), or
  /// `panel` is visible.
  public static func isShowing(
    _ panel: (any MenuBarPanelClosing)?, statusItems: [NSStatusItem]
  ) -> Bool {
    statusItems.contains { session(of: $0) != nil } || panel?.isVisible == true
  }

  /// Opens the panel as a click on the icon does; a panel that shows is left open. The step is
  /// taken again a tenth of a second later while it asks to, `attempts` steps in all; `report`,
  /// when given, hears true once the panel shows after a step that asked again, and false when
  /// the steps ran out with no panel, so the app can log either.
  public static func open(
    attempts: Int = defaultAttempts, report: (@MainActor (Bool) -> Void)? = nil
  ) {
    let items = statusItems()
    lookAgain(
      open(shown, statusItems: items, openers: openers(of: items)), attempts: attempts,
      report: report, schedule: afterATenth)
  }

  /// Closes the panel while it shows, and otherwise opens it as `open(attempts:report:)` does: a
  /// shortcut pressed again closes what it opened.
  public static func toggle(
    attempts: Int = defaultAttempts, report: (@MainActor (Bool) -> Void)? = nil
  ) {
    let items = statusItems()
    lookAgain(
      toggle(shown, statusItems: items, openers: openers(of: items)), attempts: attempts,
      report: report, schedule: afterATenth)
  }

  /// One step of opening: true to look again on a later turn. A panel that shows is left open.
  /// From macOS 27 the menu bar draws the icon in a process of its own and a press of the app's
  /// button no longer opens the panel, so the first opener asks for the panel's session, again
  /// on each step until it shows: an ask made before the menu bar has taken the item is lost, and
  /// one made while the panel opens or shows changes nothing. Before macOS 27 the button is
  /// pressed once, since a second press would close what the first opened. With no opener yet,
  /// as while the menu bar extra puts its item in, it looks again.
  public static func open(
    _ panel: (any MenuBarPanelClosing)?, statusItems: [NSStatusItem],
    openers: [any MenuBarPanelOpening]
  ) -> Bool {
    guard !isShowing(panel, statusItems: statusItems) else { return false }
    guard let opener = openers.first else { return true }
    if opener.askForPanel() { return true }
    opener.pressButton()
    return false
  }

  /// One step of toggling: closes a panel that shows, and otherwise takes
  /// `open(_:statusItems:openers:)`'s step, returning whether to look again.
  public static func toggle(
    _ panel: (any MenuBarPanelClosing)?, statusItems: [NSStatusItem],
    openers: [any MenuBarPanelOpening]
  ) -> Bool {
    if isShowing(panel, statusItems: statusItems) {
      close(panel, statusItems: statusItems)
      return false
    }
    return open(panel, statusItems: statusItems, openers: openers)
  }

  /// After a step that asks to look again, schedules the next with `schedule` and takes it while
  /// the panel doesn't show, `attempts` steps in all.
  static func lookAgain(
    _ again: Bool, attempts: Int, report: (@MainActor (Bool) -> Void)?,
    schedule: @escaping @MainActor (@escaping @MainActor () -> Void) -> Void,
    panel: @escaping @MainActor () -> (any MenuBarPanelClosing)? = { shown },
    items: @escaping @MainActor () -> [NSStatusItem] = statusItems,
    openers: @escaping @MainActor ([NSStatusItem]) -> [any MenuBarPanelOpening] = openers(of:)
  ) {
    guard again else { return }
    guard attempts > 1 else {
      report?(false)
      return
    }
    schedule {
      let current = items()
      if isShowing(panel(), statusItems: current) {
        report?(true)
        return
      }
      lookAgain(
        open(panel(), statusItems: current, openers: openers(current)), attempts: attempts - 1,
        report: report, schedule: schedule, panel: panel, items: items, openers: openers)
    }
  }

  /// Runs `step` on the main queue a tenth of a second from now.
  static func afterATenth(_ step: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
      MainActor.assumeIsolated { step() }
    }
  }

  /// What opens the panel among `items`: the status items with a button. From macOS 27 the app
  /// also holds copies of its item for the menu bar's other places, such as another display's,
  /// each with no button, which open nothing.
  public static func openers(of items: [NSStatusItem]) -> [any MenuBarPanelOpening] {
    items.filter { $0.button != nil }
  }

  /// The session a status item presents its panel through while it shows, from macOS 27; nil
  /// before it, and while the panel doesn't show.
  static func session(of item: NSStatusItem) -> NSObject? {
    guard item.responds(to: Selectors.session),
      let session = item.perform(Selectors.session)?.takeUnretainedValue() as? NSObject,
      session.responds(to: Selectors.cancel)
    else { return nil }
    return session
  }

  /// The app's status items: the menu bar extra's, read from the status bar windows that hold
  /// them, asked only of a window that answers for one.
  public static func statusItems() -> [NSStatusItem] {
    (NSApp?.windows ?? []).compactMap { window in
      guard window.responds(to: Selectors.statusItem) else { return nil }
      return window.perform(Selectors.statusItem)?.takeUnretainedValue() as? NSStatusItem
    }
  }
}
