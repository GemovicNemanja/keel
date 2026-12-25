import AppKit
import SwiftUI

/// What a helper panel's icon drags: the app bundle's file, as Finder drags an app, for a list in
/// System Settings that takes apps only from a drag, such as Full Disk Access.
public enum AppBundleDrag {
  /// The outermost application bundle that holds `url`, so a process inside a nested bundle still
  /// drags the app a person granted; `url` itself when no folder on its path is an app bundle.
  /// Throws nothing.
  public static func item(for url: URL) -> URL {
    let standard = url.standardizedFileURL
    let parts = standard.pathComponents
    guard let index = parts.firstIndex(where: { $0.lowercased().hasSuffix(".app") }) else {
      return standard
    }
    return URL(
      fileURLWithPath: NSString.path(withComponents: Array(parts[...index])), isDirectory: true)
  }

  /// The running app's own bundle. Throws nothing.
  public static var appItem: URL { item(for: Bundle.main.bundleURL) }

  /// What a drag puts on the pasteboard: the bundle's file URL, as Finder's drag does. Throws
  /// nothing.
  public static func writer(for item: URL) -> any NSPasteboardWriting {
    item as NSURL
  }

  /// What a drag offers: outside the app, a copy or a link of the file, as Finder offers System
  /// Settings; inside it, nothing, since the app takes no drop. Throws nothing.
  public static func operations(outside: Bool) -> NSDragOperation {
    outside ? [.copy, .link, .generic] : []
  }
}

/// Where a helper panel goes: beside another app's window, System Settings' by default, where the
/// screen has room, so it covers none of it, and at the bottom-right corner of the screen while
/// that window can't be read. It follows the window while it shows, since System Settings can take
/// seconds to open its window and moves it as it opens a pane, until the person moves the panel.
/// Every frame is in AppKit's screen coordinates, the origin at the bottom left.
public enum HelperPanelPlacement {
  /// The space between the panel and the window beside it.
  public static let gap: CGFloat = 12
  /// The space between the panel and the screen's edge at the corner.
  public static let margin: CGFloat = 20
  /// How long the panel waits between two looks for the window.
  public static let interval: Duration = .milliseconds(250)
  /// System Settings' bundle identifier, the app a panel sits beside by default.
  public static let systemSettings = "com.apple.systempreferences"
  /// The smallest a window may be to be the one the panel sits beside: System Settings keeps small
  /// windows of its own on the screen, some past its edges, and its settings window is never
  /// smaller.
  public static let smallest = CGSize(width: 300, height: 300)

  /// What the panel does at one look.
  public enum Step: Equatable, Sendable {
    /// Move to this origin, beside the window.
    case move(CGPoint)
    /// Stay where it is.
    case stay
    /// Stay where it is for good: the person moved it.
    case stop
  }

  /// The step from where the panel was `placed` last, where it is now, `current`, and the origin
  /// beside the window, `wanted`, nil while the window can't be read. A panel no longer where it
  /// was placed was moved by the person and stays where they put it. Throws nothing.
  public static func step(placed: CGPoint, current: CGPoint, wanted: CGPoint?) -> Step {
    guard abs(current.x - placed.x) < 1, abs(current.y - placed.y) < 1 else { return .stop }
    guard let wanted, abs(wanted.x - current.x) >= 1 || abs(wanted.y - current.y) >= 1 else {
      return .stay
    }
    return .move(CGPoint(x: wanted.x.rounded(), y: wanted.y.rounded()))
  }

  /// The origin for a panel of `panel`'s size: right of `window`, else left of it, else under it at
  /// its right edge, each only where the panel fits whole on `visible`, the visible part of the
  /// screen; otherwise, and with no window, the visible part's bottom-right corner. Throws nothing.
  public static func origin(
    panel: CGSize, window: CGRect?, visible: CGRect, gap: CGFloat = HelperPanelPlacement.gap,
    margin: CGFloat = HelperPanelPlacement.margin
  ) -> CGPoint {
    let corner = CGPoint(x: visible.maxX - margin - panel.width, y: visible.minY + margin)
    guard let window else { return corner }
    let middle = min(
      max(window.midY - panel.height / 2, visible.minY), visible.maxY - panel.height)
    let right = window.maxX + gap
    if right + panel.width <= visible.maxX {
      return CGPoint(x: right, y: middle)
    }
    let left = window.minX - gap - panel.width
    if left >= visible.minX {
      return CGPoint(x: left, y: middle)
    }
    let below = window.minY - gap - panel.height
    if below >= visible.minY {
      let x = min(max(window.maxX - panel.width, visible.minX), visible.maxX - panel.width)
      return CGPoint(x: x, y: below)
    }
    return corner
  }

  /// The frontmost ordinary window of `owners` in `list`, a window list as
  /// `CGWindowListCopyWindowInfo` returns it, front to back, turned into AppKit's coordinates with
  /// the primary screen's height: one that shows, is at least `smallest`, and lies at least partly
  /// on one of `screens`. A window's bounds, owner, layer and opacity are listed without any
  /// permission; only its title needs Screen Recording, and this reads none. Throws nothing.
  public static func frontWindow(
    in list: [[String: Any]], owners: Set<pid_t>, primaryHeight: CGFloat, screens: [CGRect],
    smallest: CGSize = HelperPanelPlacement.smallest
  ) -> CGRect? {
    for info in list {
      guard let owner = info[kCGWindowOwnerPID as String] as? pid_t, owners.contains(owner),
        (info[kCGWindowLayer as String] as? Int) == 0,
        (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
        frame.width >= smallest.width, frame.height >= smallest.height
      else { continue }
      // The window list measures from the top of the primary screen, AppKit from its bottom.
      let window = CGRect(
        x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
      guard holding(window, screens: screens) != nil else { continue }
      return window
    }
    return nil
  }

  /// The index of the screen in `screens` that holds most of `frame`, or nil when none holds any
  /// of it. Throws nothing.
  public static func holding(_ frame: CGRect, screens: [CGRect]) -> Int? {
    var best: (index: Int, area: CGFloat)?
    for (index, screen) in screens.enumerated() {
      let held = screen.intersection(frame)
      let area = held.isNull ? 0 : held.width * held.height
      if area > 0, area > (best?.area ?? 0) {
        best = (index, area)
      }
    }
    return best?.index
  }

  /// The frontmost window of the app with `bundleIdentifier` on the screen now, or nil while it
  /// has none. Throws nothing.
  @MainActor
  public static func window(of bundleIdentifier: String) -> CGRect? {
    let owners = Set(
      NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).map(
        \.processIdentifier))
    guard !owners.isEmpty,
      let list = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
      let primary = NSScreen.screens.first
    else { return nil }
    return frontWindow(
      in: list, owners: owners, primaryHeight: primary.frame.height,
      screens: NSScreen.screens.map(\.frame))
  }

  /// The visible part of the screen that holds most of `frame`, or, with no frame or none on a
  /// screen, of `fallback`, then of the main screen. Throws nothing.
  @MainActor
  public static func visibleFrame(for frame: CGRect?, fallback: NSScreen?) -> CGRect {
    let screens = NSScreen.screens
    let index = frame.flatMap { holding($0, screens: screens.map(\.frame)) }
    return (index.map { screens[$0] } ?? fallback ?? NSScreen.main ?? screens.first)?.visibleFrame
      ?? .zero
  }
}

/// Shows and closes a helper panel for the app's model of it.
@MainActor
public protocol HelperPanelPresenting<Model>: AnyObject {
  /// What the panel shows.
  associatedtype Model: Equatable
  /// Shows the panel for `model`, or shows `model` in the panel already up.
  func show(_ model: Model)
  /// Closes the panel.
  func close()
}

/// Follows the app's state of a helper panel: shows it when it appears or changes, and closes it
/// when the state no longer holds it.
public struct HelperPanelFollower<Model: Equatable> {
  /// The model shown last; nil while no panel is up.
  public private(set) var shown: Model?

  /// A follower with no panel up.
  public init() {}

  /// Shows `model` through `presenter` when it differs from the one shown, and closes the panel
  /// when `model` is nil and one is up. Throws nothing.
  @MainActor
  public mutating func follow<Presenter: HelperPanelPresenting>(
    _ model: Model?, presenter: Presenter
  ) where Presenter.Model == Model {
    defer { shown = model }
    if let model {
      if model != shown { presenter.show(model) }
    } else if shown != nil {
      presenter.close()
    }
  }
}

/// A helper panel on the screen: borderless and non-activating, floating over the app it sits
/// beside on every space, never key or main, so the person's clicks and keys stay with that app.
/// It sits beside that app's window (`HelperPanelPlacement`) and follows it until the person moves
/// the panel.
@MainActor
public final class FloatingHelperPanel {
  private let beside: String
  private let appearance: NSAppearance.Name?
  private var panel: NonKeyPanel?
  private var host: NSView?
  private var placing: Task<Void, Never>?

  /// A panel that sits beside the app with `bundleIdentifier`, System Settings by default, in
  /// `appearance`, or the system's when nil.
  public init(
    beside bundleIdentifier: String = HelperPanelPlacement.systemSettings,
    appearance: NSAppearance.Name? = nil
  ) {
    beside = bundleIdentifier
    self.appearance = appearance
  }

  /// Whether the panel is up.
  public var isShowing: Bool { panel != nil }

  /// Shows `content` in the panel, or in the panel already up, which keeps its place. A new panel
  /// goes beside the app's window, or on `fallback`'s screen while it can't be read. Throws
  /// nothing.
  public func show<Content: View>(_ content: Content, fallback: NSScreen?) {
    if let host = host as? FirstMouseHostingView<Content> {
      host.rootView = content
      return
    }
    placing?.cancel()
    panel?.orderOut(nil)
    let host = FirstMouseHostingView(rootView: content)
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let panel = NonKeyPanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.contentView = host
    panel.isFloatingPanel = true
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isReleasedWhenClosed = false
    panel.isMovableByWindowBackground = true
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.appearance = appearance.flatMap(NSAppearance.init(named:))
    let window = HelperPanelPlacement.window(of: beside)
    let visible = HelperPanelPlacement.visibleFrame(for: window, fallback: fallback)
    let origin = HelperPanelPlacement.origin(panel: size, window: window, visible: visible)
    panel.setFrameOrigin(CGPoint(x: origin.x.rounded(), y: origin.y.rounded()))
    panel.orderFrontRegardless()
    panel.invalidateShadow()
    self.panel = panel
    self.host = host
    follow(panel, fallback: fallback)
  }

  /// Closes the panel. Throws nothing.
  public func close() {
    placing?.cancel()
    placing = nil
    panel?.orderOut(nil)
    panel = nil
    host = nil
  }

  /// Looks for the app's window while the panel shows and keeps beside it, until the person moves
  /// the panel (`HelperPanelPlacement.step(placed:current:wanted:)`).
  private func follow(_ panel: NonKeyPanel, fallback: NSScreen?) {
    let beside = beside
    placing = Task { @MainActor [weak panel] in
      var placed = panel?.frame.origin ?? .zero
      while !Task.isCancelled {
        try? await Task.sleep(for: HelperPanelPlacement.interval)
        guard !Task.isCancelled, let panel else { return }
        let wanted = HelperPanelPlacement.window(of: beside).map { window in
          HelperPanelPlacement.origin(
            panel: panel.frame.size, window: window,
            visible: HelperPanelPlacement.visibleFrame(for: window, fallback: fallback))
        }
        switch HelperPanelPlacement.step(
          placed: placed, current: panel.frame.origin, wanted: wanted)
        {
        case .move(let origin):
          panel.setFrameOrigin(origin)
          placed = panel.frame.origin
        case .stay:
          continue
        case .stop:
          return
        }
      }
    }
  }
}

/// A panel that is never key or main, so it takes no focus from the app beside it.
final class NonKeyPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

/// A hosting view whose first click acts, since its panel is never key.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// An icon that drags a file as Finder drags it, `AppBundleDrag`'s item and operations, starting on
/// the first click in a panel that never becomes key. The app gives the icon's accessibility label
/// and hint on the view that holds it.
public struct FileDragSource: NSViewRepresentable {
  let icon: NSImage
  let item: URL

  /// An icon showing `icon` that drags `item`.
  public init(icon: NSImage, item: URL) {
    self.icon = icon
    self.item = item
  }

  /// The drag source view. Throws nothing.
  public func makeNSView(context: Context) -> NSImageView {
    let view = DragSourceView()
    view.imageScaling = .scaleProportionallyUpOrDown
    view.isEditable = false
    view.setAccessibilityElement(false)
    update(view)
    return view
  }

  /// Shows the icon and item now given. Throws nothing.
  public func updateNSView(_ view: NSImageView, context: Context) {
    update(view)
  }

  private func update(_ view: NSImageView) {
    view.image = icon
    (view as? DragSourceView)?.item = item
  }
}

final class DragSourceView: NSImageView, NSDraggingSource {
  var item: URL?

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  // The drag starts on the first move with the button down; the image view's own handling would
  // take the click as the start of an edit.
  override func mouseDown(with event: NSEvent) {}

  override func mouseDragged(with event: NSEvent) {
    guard let item, let image else { return }
    let dragged = NSDraggingItem(pasteboardWriter: AppBundleDrag.writer(for: item))
    dragged.setDraggingFrame(bounds, contents: image)
    beginDraggingSession(with: [dragged], event: event, source: self)
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    AppBundleDrag.operations(outside: context == .outsideApplication)
  }
}
