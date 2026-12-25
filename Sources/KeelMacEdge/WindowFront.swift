import AppKit

/// What a window does to come forward: an `NSWindow`, or a stand-in in a test.
@MainActor
protocol RaisableWindow: AnyObject {
  func makeKeyAndOrderFront(_ sender: Any?)
  func orderFrontRegardless()
  /// Whether it is on screen, so a closed window is never brought back.
  var isVisible: Bool { get }
  /// Its level, which a system dialog's wait lifts above other apps' windows.
  var level: NSWindow.Level { get set }
}

extension NSWindow: RaisableWindow {}

/// What may take the keyboard after another window closed: an `NSWindow`, or a stand-in.
@MainActor
protocol KeyableWindow: AnyObject {
  var isVisible: Bool { get }
  var canBecomeKey: Bool { get }
  func makeKeyAndOrderFront(_ sender: Any?)
}

extension NSWindow: KeyableWindow {}

/// How a menu bar app becomes the active app for a window the person asked for.
@MainActor
enum WindowActivation {
  /// Activates the app ahead of the one in front. The cooperative `activate()` is only a request,
  /// and macOS refuses it to an accessory app while another app is active and no panel of the
  /// app holds the keyboard, as after a system dialog, which hands the keyboard back to the app
  /// that was active before: the window the person asked for came back behind that app's
  /// windows, or without the keyboard. The follower asks for this only for the person's own
  /// opening, never for a window the app opens by itself.
  static func activate() {
    NSApp?.activate(ignoringOtherApps: true)
  }
}

/// Keeps the app's windows where the person expects them across activations and system dialogs.
///
/// A raise asked for while the app was not active is completed once macOS has made it active:
/// activation finishes after the raise returns, and as it does AppKit orders the app's windows
/// itself, which after a system dialog brought another of the app's windows over the one the
/// person was in. So the window the raise named is made key and front again then.
///
/// It also keeps the window whose press showed a system dialog, such as an authentication
/// prompt, above other apps' windows while the dialog is up (`lift(_:)`). When the dialog goes,
/// macOS makes the app that was active before active again, passing over the accessory app the
/// dialog came from, and that app's windows came over the window until the answer's raise brought
/// it back: the window disappeared for a moment. At the floating level it stays under the dialog,
/// which macOS draws higher still. It goes back to its own level once the answer has been
/// followed (`answered()`), and, when that raised it, once the activation the raise asked for
/// completes and it is in front of that app on its own.
@MainActor
public final class WindowFront {
  /// The app's keeper, which hears the app's activation.
  public static let shared = WindowFront(observing: true)

  private weak var held: RaisableWindow?
  private var observer: NSObjectProtocol?
  /// The windows kept above other apps while a dialog is up, each with the level it had.
  private var lifted: [(kept: Weak, level: NSWindow.Level)] = []
  /// How many dialogs are up: each lift is one, and each answer ends one.
  private var dialogs = 0
  /// Whether the lifted windows go back to their levels once the app becomes active: the last
  /// dialog answered, and its raise waits for the activation.
  private var lowerOnActivation = false

  /// A window held without keeping it open.
  struct Weak {
    weak var window: RaisableWindow?
  }

  /// A keeper that hears the app's activation itself, or, with `observing` false, one a test
  /// tells with `appBecameActive()`.
  init(observing: Bool = false) {
    guard observing else { return }
    observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.appBecameActive() }
    }
  }

  /// The window a raise brought forward: held until the activation it asked for completes while
  /// the app `wasActive` not, and let go otherwise, since an active app orders nothing itself.
  func raised(_ window: RaisableWindow, wasActive: Bool) {
    held = wasActive ? nil : window
  }

  /// The app became active: the window the last raise named comes to the front with the keyboard
  /// again, while it is still on screen, and is let go; the windows an answered dialog kept above
  /// other apps go back to their levels.
  func appBecameActive() {
    defer {
      if lowerOnActivation { lower() }
    }
    guard let window = held else { return }
    held = nil
    guard window.isVisible else { return }
    window.makeKeyAndOrderFront(nil)
  }

  /// A system dialog shows for a press in `windows`: they stay above other apps' windows until it
  /// answers.
  func lift(_ windows: [RaisableWindow]) {
    dialogs += 1
    lowerOnActivation = false
    for window in windows where !lifted.contains(where: { $0.kept.window === window }) {
      lifted.append((Weak(window: window), window.level))
      window.level = .floating
    }
  }

  /// Tells the keeper that a system dialog a snapshot showed has answered and the snapshot after
  /// the answer has been followed. Once no dialog is up, the windows it kept above other apps go
  /// back to their levels: at once, unless the answer's raise waits for the app's activation, and
  /// then once that completes. An answer with no dialog up changes nothing.
  public func answered() {
    dialogs = max(0, dialogs - 1)
    guard dialogs == 0 else { return }
    if held == nil {
      lower()
    } else {
      lowerOnActivation = true
    }
  }

  /// Puts every lifted window back at the level it had.
  private func lower() {
    lowerOnActivation = false
    for (kept, level) in lifted {
      kept.window?.level = level
    }
    lifted = []
  }
}

/// Which of the app's windows an action came from: the window of the press or key AppKit is
/// handling as the view sends it. A view sends a press's action while AppKit handles the event,
/// so an event older than `fresh` is one the app handled before, and the action is no press's: a
/// notification's, a link's or an answer the system gave later.
public enum ActionOrigin {
  /// How old, in seconds, the event AppKit handles last may be for the action to be its press's.
  static let fresh: TimeInterval = 1

  /// The window `event` was in, when it is the person's press or key handled now, `now` being the
  /// system's uptime, the clock an event's timestamp counts on. An app reads it with
  /// `NSApp.currentEvent` as it sends an action, and hands it to the window follower.
  @MainActor
  public static func window(
    of event: NSEvent?, now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> NSWindow? {
    guard let event, isPress(event.type, at: event.timestamp, now: now) else { return nil }
    return event.window
  }

  /// Whether an event of `type` at `at` is the person's press or key handled at `now`.
  static func isPress(_ type: NSEvent.EventType, at: TimeInterval, now: TimeInterval) -> Bool {
    let presses: Set<NSEvent.EventType> = [
      .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
      .otherMouseDown, .otherMouseUp, .keyDown, .keyUp,
    ]
    return presses.contains(type) && at <= now && now - at <= fresh
  }
}
