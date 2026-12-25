import AppKit
import SwiftUI

/// One kind of window the app opens, at most one of each at a time.
public struct WindowSurface: Equatable, Sendable {
  /// The window's name, distinct among the app's surfaces; a snapshot names its window by it.
  public var key: String
  /// Whether the window shows the close and minimise controls over its title bar.
  public var controls: Bool
  /// Whether the window closes as soon as a snapshot drops its view, as a question its answer
  /// ends does; every other window closes only when a snapshot names it closed.
  public var closesWithItsView: Bool

  /// A surface named `key`, with the window controls unless `controls` is false, closing only
  /// when a snapshot names it closed unless `closesWithItsView` is true.
  public init(key: String, controls: Bool = true, closesWithItsView: Bool = false) {
    self.key = key
    self.controls = controls
    self.closesWithItsView = closesWithItsView
  }
}

/// What one window shows in a snapshot, and what its close and its taking the keyboard send.
@MainActor
public struct WindowView {
  /// The window's title, which the window list and VoiceOver read; the app draws its own bar.
  public var title: String
  /// The window's content, with whatever the app hosts around every window (its tooltip host,
  /// its design) already applied.
  public var content: AnyView
  /// What the window's close button sends: the app's own close, which closes nothing itself; the
  /// window closes once a later snapshot names it closed. Nil closes the window at once.
  public var close: (@MainActor () -> Void)?
  /// What the window sends each time it becomes key; nil sends nothing.
  public var becameKey: (@MainActor () -> Void)?

  /// A view titled `title` showing `content`, whose close button sends `close` and which sends
  /// `becameKey` each time it takes the keyboard.
  public init(
    title: String, content: AnyView, close: (@MainActor () -> Void)? = nil,
    becameKey: (@MainActor () -> Void)? = nil
  ) {
    self.title = title
    self.content = content
    self.close = close
    self.becameKey = becameKey
  }
}

/// One snapshot of the app's windows: what each shows, and what the person asked of them.
@MainActor
public struct WindowSnapshot {
  /// Each showing window's view, by its surface's key.
  public var views: [String: WindowView]
  /// The windows to come forward with the keyboard: the ones the person opened or asked for
  /// again with this snapshot's action.
  public var raised: [String]
  /// The windows the person closed, which close once their view is gone.
  public var closed: [String]
  /// Whether this snapshot shows a system dialog for the person's press, such as an
  /// authentication prompt; the window the press was in stays above other apps until
  /// `WindowFront.answered()`.
  public var showsDialog: Bool

  /// A snapshot of `views`, raising `raised`, closing `closed`, and showing a dialog when
  /// `showsDialog` is true.
  public init(
    views: [String: WindowView] = [:], raised: [String] = [], closed: [String] = [],
    showsDialog: Bool = false
  ) {
    self.views = views
    self.raised = raised
    self.closed = closed
    self.showsDialog = showsDialog
  }
}

/// What the follower does with a surface's window for one snapshot.
enum WindowStep: Equatable {
  /// Open it, or draw the snapshot's view in it: the snapshot holds its view.
  case show
  /// Close it: the snapshot names it closed, or it closes with its view.
  case close
  /// Leave it showing what it last showed: its view is missing, but nothing closed it.
  case keep
  /// Nothing: no view and no window.
  case none
}

/// Opens, fits, raises and closes a menu bar app's windows, one per surface, as each snapshot
/// says. The app keeps no window of its own choosing: a window shows while a snapshot holds its
/// view and closes only when one names it closed, so a view missing for a moment leaves the
/// window showing what it last showed. A window comes forward with the keyboard only when a
/// snapshot raises it; one the app opens by itself comes forward without it. Every frame is
/// `WindowPlacement`'s, refitted whenever the content's own size changes. A window that closes
/// while it holds the keyboard hands it to the frontmost of the app's windows still showing,
/// which AppKit does not do for an accessory app. No window hides when the app stops being the
/// active one.
@MainActor
public final class WindowFollower: NSObject, NSWindowDelegate {
  let surfaces: [WindowSurface]
  let bounds: WindowBounds
  private let front: WindowFront
  /// Whether windows are kept from the window server until first ordered, as a test makes them.
  private let deferred: Bool
  private let bring: @MainActor (RaisableWindow, WindowArrival) -> Void
  private var windows: [String: NSWindow] = [:]
  private var hosts: [String: WindowHost] = [:]
  /// Each open window's close as its view last gave it, which its close button sends while the
  /// window shows what it last showed.
  private var closes: [String: @MainActor () -> Void] = [:]
  private var becameKey: [String: @MainActor () -> Void] = [:]
  /// The size each window is on its way to on an animated resize, until it gets there.
  private var resizing: [String: CGSize] = [:]
  private lazy var refits = WindowRefits { [weak self] key in
    guard let self, let window = windows[key], let host = hosts[key] else { return }
    fit(window, host: host, isNew: false)
  }

  /// A follower of `surfaces`, in the order they open, whose windows keep to `bounds`.
  public convenience init(surfaces: [WindowSurface], bounds: WindowBounds) {
    self.init(surfaces: surfaces, bounds: bounds, front: .shared)
  }

  /// A follower that keeps windows across dialogs with `front`, makes them `deferred` and brings
  /// them forward through `bring`, by default `bringForward(_:_:front:)`.
  init(
    surfaces: [WindowSurface], bounds: WindowBounds, front: WindowFront, deferred: Bool = false,
    bring: (@MainActor (RaisableWindow, WindowArrival) -> Void)? = nil
  ) {
    self.surfaces = surfaces
    self.bounds = bounds
    self.front = front
    self.deferred = deferred
    self.bring = bring ?? { window, arrival in Self.bringForward(window, arrival, front: front) }
    super.init()
  }

  /// Whether any window is open.
  public var anyOpen: Bool { !windows.isEmpty }

  /// Opens, updates, raises and closes the windows as `snapshot` says. `origin` is the window the
  /// person's press was in when they sent the action that led to it (`ActionOrigin`), or nil: a
  /// window they open from it opens on its screen.
  public func follow(_ snapshot: WindowSnapshot, origin: NSWindow? = nil) {
    var keyed: [RaisableWindow] = []
    for surface in surfaces {
      let view = snapshot.views[surface.key]
      let isOpen = windows[surface.key] != nil
      let step = Self.step(
        of: surface, hasView: view != nil, isOpen: isOpen, closed: snapshot.closed)
      switch step {
      case .show:
        guard let view else { continue }
        closes[surface.key] = view.close
        becameKey[surface.key] = view.becameKey
        let arrival = Self.arrival(of: surface, isNew: !isOpen, raised: snapshot.raised)
        let screen = WindowPlacement.opening(
          arrival, origin: origin.flatMap { $0.isVisible ? $0.screen : nil }, main: NSScreen.main)
        let window = show(surface, view: view, screen: screen)
        bring(window, arrival)
        if arrival == .withKeyboard { keyed.append(window) }
      case .close:
        guard let window = forget(surface.key) else { continue }
        let wasKey = window.isKeyWindow
        window.close()
        if wasKey { Self.keyNext(among: Array(windows.values)) }
      case .keep:
        becameKey[surface.key] = nil
      case .none:
        break
      }
    }
    if snapshot.showsDialog {
      front.lift(Self.asking(raised: keyed, origin: origin, ordered: orderedOpen()))
    }
  }

  /// What becomes of a surface's window: shown while the snapshot holds its view; closed only
  /// when the snapshot names it closed, or with its view for a surface that closes so; and
  /// otherwise, while it is open, left showing what it last showed.
  static func step(of surface: WindowSurface, hasView: Bool, isOpen: Bool, closed: [String])
    -> WindowStep
  {
    if hasView { return .show }
    guard isOpen else { return .none }
    if surface.closesWithItsView || closed.contains(surface.key) { return .close }
    return .keep
  }

  /// How a surface's window comes forward: with the keyboard exactly when the snapshot raises it,
  /// otherwise quietly when it is new and not at all when it was open.
  static func arrival(of surface: WindowSurface, isNew: Bool, raised: [String]) -> WindowArrival {
    if raised.contains(surface.key) { return .withKeyboard }
    return isNew ? .quietly : .unmoved
  }

  /// The windows a dialog's wait keeps above other apps: the ones the same snapshot brought
  /// forward with the keyboard, as a page that opens and asks by itself; otherwise the one the
  /// person's press was in, `origin`, while it shows; otherwise the frontmost showing of
  /// `ordered`, the app's windows front to back.
  static func asking(
    raised: [RaisableWindow], origin: RaisableWindow?, ordered: [RaisableWindow]
  ) -> [RaisableWindow] {
    if !raised.isEmpty { return raised }
    if let origin, origin.isVisible, ordered.contains(where: { $0 === origin }) { return [origin] }
    return ordered.first { $0.isVisible }.map { [$0] } ?? []
  }

  /// Brings `window` forward as `arrival` says, activating the app through `activate` and
  /// keeping the window in front once the activation completes through `front`.
  static func bringForward(
    _ window: RaisableWindow, _ arrival: WindowArrival,
    activate: @MainActor () -> Void = WindowActivation.activate,
    isActive: @MainActor () -> Bool = { NSApp?.isActive ?? false },
    front: WindowFront
  ) {
    switch arrival {
    case .withKeyboard:
      // Activation completes after this returns, and AppKit then orders the app's windows as it
      // picks, so the window is held and brought front again once it has.
      front.raised(window, wasActive: isActive())
      // The menu bar panel, a link and the launch leave an accessory app inactive, so it
      // activates before the window takes the keyboard. An app that closes its menu bar panel
      // for the same action closes it after this, while the panel still holds the keyboard,
      // which is when macOS grants the activation.
      activate()
      window.makeKeyAndOrderFront(nil)
    case .quietly:
      window.orderFrontRegardless()
    case .unmoved:
      break
    }
  }

  /// Gives the keyboard to the window under one of the app's that just closed while it held it:
  /// AppKit hands it to no other window of an accessory app, so the window under one opened over
  /// it stayed inactive once that closed. The next is the frontmost of `remaining` that can take
  /// it, by AppKit's order front to back.
  static func keyNext(among remaining: [NSWindow]) {
    let order = NSApp?.orderedWindows ?? []
    let ranked = remaining.sorted { lhs, rhs in
      (order.firstIndex(of: lhs) ?? Int.max) < (order.firstIndex(of: rhs) ?? Int.max)
    }
    nextKey(ranked.map { $0 as KeyableWindow })?.makeKeyAndOrderFront(nil)
  }

  /// The window to take the keyboard from `ranked`, front to back: the first one showing that can
  /// take it.
  static func nextKey(_ ranked: [KeyableWindow]) -> KeyableWindow? {
    ranked.first { $0.isVisible && $0.canBecomeKey }
  }

  /// A new window for `surface` around `host`, not yet ordered or placed. It stays where it is
  /// while the app isn't active, as a system dialog leaves it, and never hides with the app's
  /// deactivation: only the person closes it. `deferred` keeps it from the window server until it
  /// is first ordered.
  static func window(for surface: WindowSurface, host: NSView, title: String, deferred: Bool)
    -> NSWindow
  {
    let style: NSWindow.StyleMask =
      surface.controls
      ? [.titled, .closable, .miniaturizable, .fullSizeContentView]
      : [.titled, .fullSizeContentView]
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: style,
      backing: .buffered, defer: deferred)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = title
    window.isReleasedWhenClosed = false
    window.hidesOnDeactivate = false
    window.isMovableByWindowBackground = true
    window.identifier = NSUserInterfaceItemIdentifier(surface.key)
    window.contentView = host
    if surface.controls {
      window.standardWindowButton(.zoomButton)?.isEnabled = false
    } else {
      for button: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
        window.standardWindowButton(button)?.isHidden = true
      }
    }
    return window
  }

  /// Whether a window of `current` size fitted to `fitted` takes a new frame: a new window
  /// always; an open one the person moved stays where they put it until its size changes, and
  /// one already on its way to `fitted` on an animated resize, as a fit its own frames bring
  /// finds it, asks for nothing.
  static func resizes(isNew: Bool, current: CGSize, fitted: CGSize, resizingTo: CGSize?) -> Bool {
    isNew || (fitted != current && fitted != resizingTo)
  }

  /// Whether a window takes its new size on the system's own animated resize: an open window on
  /// the screen whose height changes by a point or more. A window opening, one the person is
  /// resizing and every window under Reduce Motion take their size at once.
  static func animatesResize(
    isNew: Bool, onScreen: Bool, liveResize: Bool, reduceMotion: Bool, from: CGSize, to: CGSize
  ) -> Bool {
    !isNew && onScreen && !liveResize && !reduceMotion && abs(to.height - from.height) >= 1
  }

  /// The surface's window with the snapshot's view, opened on `screen` when it wasn't, not yet
  /// ordered.
  private func show(_ surface: WindowSurface, view: WindowView, screen: NSScreen?) -> NSWindow {
    if let window = windows[surface.key], let host = hosts[surface.key] {
      host.show(view.content)
      window.title = view.title
      fit(window, host: host, isNew: false)
      return window
    }
    let host = WindowHost(rootView: view.content)
    // The app draws its own title bar with the native controls over its start, so the content
    // starts at the window's top rather than under the title bar's safe area, which would push
    // it down and make the window taller than its content.
    host.safeAreaRegions = []
    let window = Self.window(for: surface, host: host, title: view.title, deferred: deferred)
    window.delegate = self
    windows[surface.key] = window
    hosts[surface.key] = host
    let key = surface.key
    host.contentSizeChanged = { [weak self] in self?.refits.request(key) }
    fit(window, host: host, isNew: true, screen: screen)
    return window
  }

  /// Lets go of the surface's window, returning it.
  private func forget(_ key: String) -> NSWindow? {
    hosts[key]?.contentSizeChanged = nil
    hosts[key] = nil
    closes[key] = nil
    becameKey[key] = nil
    resizing[key] = nil
    let window = windows.removeValue(forKey: key)
    window?.delegate = nil
    return window
  }

  /// Sizes and places the window as `WindowPlacement` says. It runs for each snapshot and each
  /// time the content's own size changes, so a section opened or closed in the window grows or
  /// shrinks it, its top edge kept. A new window goes on `screen`; an open one stays on its own
  /// and moves only when its size changes. The bound and the frame come from that one screen: a
  /// window not yet shown reports the screen under its placeholder frame, which needn't be where
  /// it shows.
  private func fit(_ window: NSWindow, host: NSView, isNew: Bool, screen: NSScreen? = nil) {
    let fitting = host.fittingSize
    let content = window.frameRect(forContentRect: NSRect(origin: .zero, size: fitting)).size
    let shown = isNew ? screen ?? NSScreen.main : window.screen ?? NSScreen.main
    guard let visible = shown?.visibleFrame else {
      window.setContentSize(fitting)
      return
    }
    let frame = WindowPlacement.frame(
      content: content, current: isNew ? nil : window.frame, visible: visible,
      others: isNew ? openFrames(besides: window, on: visible) : [], bounds: bounds)
    let key = window.identifier?.rawValue ?? ""
    if resizing[key] == window.frame.size { resizing[key] = nil }
    let asks = Self.resizes(
      isNew: isNew, current: window.frame.size, fitted: frame.size, resizingTo: resizing[key])
    guard asks else { return }
    let animate = Self.animatesResize(
      isNew: isNew, onScreen: window.isVisible, liveResize: window.inLiveResize,
      reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
      from: window.frame.size, to: frame.size)
    resizing[key] = animate ? frame.size : nil
    window.setFrame(frame, display: true, animate: animate)
    if window.frame.size == frame.size { resizing[key] = nil }
    // A size the content took while the resize ran is fitted at the next turn.
    if animate { refits.request(key) }
  }

  /// The app's open windows, front to back as AppKit orders them.
  private func orderedOpen() -> [RaisableWindow] {
    let ours = Set(windows.values.map(ObjectIdentifier.init))
    return (NSApp?.orderedWindows ?? []).filter { ours.contains(ObjectIdentifier($0)) }
  }

  /// The frames of the app's other windows showing on the screen whose visible frame is
  /// `visible`, front to back, which a new window opens clear of.
  private func openFrames(besides window: NSWindow, on visible: CGRect) -> [CGRect] {
    let ours = Set(windows.values.map(ObjectIdentifier.init))
    return (NSApp?.orderedWindows ?? [])
      .filter { $0 !== window && $0.isVisible && ours.contains(ObjectIdentifier($0)) }
      .map(\.frame)
      .filter { $0.intersects(visible) }
  }

  /// Sends the window's `becameKey`.
  public func windowDidBecomeKey(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, let key = window.identifier?.rawValue
    else { return }
    becameKey[key]?()
  }

  /// Sends the window's close and keeps it open until a snapshot names it closed; with no close,
  /// lets it close and lets it go.
  public func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard let key = sender.identifier?.rawValue, windows[key] === sender else { return true }
    guard let close = closes[key] else {
      _ = forget(key)
      return true
    }
    close()
    return false
  }
}

/// A window's hosting view, which says each time its content's own size changes. A snapshot's
/// new content is fitted where it arrives, but a change that is the window's own state, such as a
/// section the person opened, brings no snapshot, and the hosting view's constraints alone never
/// grow a window whose body can scroll.
///
/// Its root view never changes: each snapshot's content reaches it through `show(_:)`, which
/// publishes it to the root and lays it out at once, so the window is fitted to it as to a new
/// root view. A new root view is a new update in which SwiftUI runs no insertion or removal
/// transition, so a panel shown by an `if` would pop in; published, the same content arrives on
/// its views' own animations inside the window.
final class WindowHost: NSHostingView<AnyView> {
  /// Called after the content's size changed, during SwiftUI's update.
  var contentSizeChanged: (@MainActor () -> Void)?
  /// What the root view shows.
  let content: WindowContent

  required init(rootView: AnyView) {
    let content = WindowContent(view: rootView)
    self.content = content
    super.init(rootView: AnyView(WindowRoot(content: content)))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  /// Shows `view` in place of what the window showed, laid out at once, so the window fits it
  /// where it arrives.
  func show(_ view: AnyView) {
    content.view = view
    layoutSubtreeIfNeeded()
  }

  override func invalidateIntrinsicContentSize() {
    super.invalidateIntrinsicContentSize()
    contentSizeChanged?()
  }
}

/// The content a window's root view shows, replaced with each snapshot.
@MainActor
final class WindowContent: ObservableObject {
  @Published var view: AnyView

  init(view: AnyView) {
    self.view = view
  }
}

/// A window's one root view, showing its content as it is published.
struct WindowRoot: View {
  @ObservedObject var content: WindowContent

  var body: some View {
    content.view
  }
}

/// The windows whose content changed size, each fitted once at the run loop's next turn rather
/// than inside the SwiftUI update that reported it, however many times that reported it.
@MainActor
final class WindowRefits {
  private var due: Set<String> = []
  private let fit: @MainActor (String) -> Void

  init(fit: @escaping @MainActor (String) -> Void) {
    self.fit = fit
  }

  /// Asks for the window `key` to be fitted at the run loop's next turn.
  func request(_ key: String) {
    guard due.insert(key).inserted else { return }
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.due.remove(key) != nil else { return }
        self.fit(key)
      }
    }
  }
}
