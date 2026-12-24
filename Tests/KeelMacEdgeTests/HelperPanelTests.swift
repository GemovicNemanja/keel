import AppKit
import Testing

@testable import KeelMacEdge

/// Records what a follower asked the panel to do instead of showing it.
@MainActor
final class RecordingPanel: HelperPanelPresenting {
  var shown: [String] = []
  var closed = 0

  func show(_ model: String) { shown.append(model) }
  func close() { closed += 1 }
}

struct AppBundleDragTests {
  /// The grant belongs to the outer app bundle, so the icon drags it from wherever the process
  /// runs inside it, and only the bundle, never a file within it.
  @Test func theIconDragsTheOuterAppBundle() {
    let app = URL(fileURLWithPath: "/Applications/Example.app")
    #expect(AppBundleDrag.item(for: app).path == "/Applications/Example.app")
    #expect(
      AppBundleDrag.item(
        for: URL(
          fileURLWithPath: "/Applications/Example.app/Contents/Library/LoginItems/Helper.app")
      ).path == "/Applications/Example.app")
    #expect(
      AppBundleDrag.item(for: URL(fileURLWithPath: "/opt/Apps/Example.APP/Contents/MacOS/Example"))
        .path == "/opt/Apps/Example.APP")
    #expect(AppBundleDrag.item(for: app).hasDirectoryPath)
    // Outside any app bundle, as a test runner is, the bundle read at run time is its own.
    let elsewhere = URL(fileURLWithPath: "/usr/local/bin/tool")
    #expect(AppBundleDrag.item(for: elsewhere) == elsewhere)
    #expect(AppBundleDrag.appItem == AppBundleDrag.item(for: Bundle.main.bundleURL))
  }

  /// The drag carries the bundle's file URL, which is what System Settings' list takes from
  /// Finder, and offers a copy or a link outside the app and nothing inside it.
  @MainActor @Test func theDragCarriesTheBundlesFileURL() throws {
    let app = URL(fileURLWithPath: "/Applications/Example.app", isDirectory: true)
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let writer = AppBundleDrag.writer(for: app)
    #expect(writer.writableTypes(for: pasteboard).contains(.fileURL))
    pasteboard.clearContents()
    #expect(pasteboard.writeObjects([writer]))
    let read = try #require(pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL])
    #expect(read.map(\.path) == ["/Applications/Example.app"])
    #expect(AppBundleDrag.operations(outside: true) == [.copy, .link, .generic])
    #expect(AppBundleDrag.operations(outside: false) == [])
  }

  /// The icon drags on the first click, in a panel that is never key.
  @MainActor @Test func theIconTakesTheFirstClick() {
    let view = DragSourceView()
    #expect(view.acceptsFirstMouse(for: nil))
    #expect(NonKeyPanel.instancesRespond(to: #selector(getter: NSWindow.canBecomeKey)))
  }
}

struct HelperPanelPlacementTests {
  /// Beside the window where the screen has room, so it stays clear; otherwise at the
  /// bottom-right corner of the visible screen.
  @Test func thePanelSitsBesideTheWindowWhereItFits() {
    let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let panel = CGSize(width: 340, height: 80)
    let gap = HelperPanelPlacement.gap
    let margin = HelperPanelPlacement.margin
    let corner = CGPoint(x: 1440 - margin - 340, y: margin)
    #expect(HelperPanelPlacement.origin(panel: panel, window: nil, visible: visible) == corner)

    // Room on the right: right of the window, its middle at the window's.
    let window = CGRect(x: 300, y: 200, width: 715, height: 600)
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: window, visible: visible)
        == CGPoint(x: window.maxX + gap, y: window.midY - 40))
    // No room on the right: on the left.
    let rightward = CGRect(x: 600, y: 200, width: 715, height: 600)
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: rightward, visible: visible)
        == CGPoint(x: 600 - gap - 340, y: rightward.midY - 40))
    // Neither side: under the window at its right edge.
    let wide = CGRect(x: 100, y: 300, width: 1240, height: 500)
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: wide, visible: visible)
        == CGPoint(x: wide.maxX - 340, y: 300 - gap - 80))
    // The window fills the screen: the corner.
    #expect(HelperPanelPlacement.origin(panel: panel, window: visible, visible: visible) == corner)
    // A window near the top keeps the panel on the screen.
    let high = CGRect(x: 300, y: 820, width: 715, height: 40)
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: high, visible: visible).y == CGFloat(795))
    // An app's own spacing.
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: nil, visible: visible, margin: 8)
        == CGPoint(x: 1440 - 8 - 340, y: 8))
    #expect(
      HelperPanelPlacement.origin(panel: panel, window: window, visible: visible, gap: 4).x
        == window.maxX + 4)
  }

  /// The app's frontmost ordinary window, from the bounds the window list gives without any
  /// permission, turned from its top-down measure into AppKit's.
  @Test func theWindowIsReadFromTheWindowList() {
    func window(_ owner: pid_t, layer: Int, _ frame: CGRect) -> [String: Any] {
      [
        kCGWindowOwnerPID as String: owner,
        kCGWindowLayer as String: layer,
        kCGWindowBounds as String: frame.dictionaryRepresentation as NSDictionary,
      ]
    }
    let screens = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
    let list = [
      window(7, layer: 0, CGRect(x: 0, y: 0, width: 500, height: 400)),
      window(42, layer: 25, CGRect(x: 10, y: 10, width: 30, height: 30)),
      window(42, layer: 0, CGRect(x: 200, y: 100, width: 715, height: 600)),
      window(42, layer: 0, CGRect(x: 0, y: 0, width: 715, height: 600)),
    ]
    let found = CGRect(x: 200, y: 900 - 700, width: 715, height: 600)
    #expect(
      HelperPanelPlacement.frontWindow(
        in: list, owners: [42], primaryHeight: 900, screens: screens) == found)
    #expect(
      HelperPanelPlacement.frontWindow(in: list, owners: [9], primaryHeight: 900, screens: screens)
        == nil)
    #expect(
      HelperPanelPlacement.frontWindow(in: [], owners: [42], primaryHeight: 900, screens: screens)
        == nil)

    // The app's own small windows, one past the screens' left edge, a clear one, and one on no
    // screen, are passed over for its main window.
    var clear = window(42, layer: 0, CGRect(x: 300, y: 100, width: 715, height: 600))
    clear[kCGWindowAlpha as String] = 0.0
    let crowded = [
      window(42, layer: 0, CGRect(x: -234, y: 692, width: 103, height: 177)),
      clear,
      window(42, layer: 0, CGRect(x: 3000, y: 100, width: 715, height: 600)),
      window(42, layer: 0, CGRect(x: 200, y: 100, width: 715, height: 600)),
    ]
    #expect(
      HelperPanelPlacement.frontWindow(
        in: crowded, owners: [42], primaryHeight: 900, screens: screens) == found)
    // A smaller bound of the app's own takes a small window on the screen.
    let small = [window(42, layer: 0, CGRect(x: 40, y: 50, width: 103, height: 177))] + crowded
    #expect(
      HelperPanelPlacement.frontWindow(
        in: small, owners: [42], primaryHeight: 900, screens: screens,
        smallest: CGSize(width: 50, height: 50))
        == CGRect(x: 40, y: 900 - 227, width: 103, height: 177))
    #expect(
      HelperPanelPlacement.frontWindow(
        in: small, owners: [42], primaryHeight: 900, screens: screens)
        == found)
  }

  /// The screen that holds most of a window; none for a window on no screen, which then takes the
  /// panel's fallback rather than whichever screen comes first.
  @Test func theScreenHoldingMostOfAWindowIsTheOneItLiesOn() {
    let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let above = CGRect(x: 0, y: 982, width: 5120, height: 1440)
    let screens = [laptop, above]
    #expect(
      HelperPanelPlacement.holding(
        CGRect(x: 2190, y: 1300, width: 740, height: 600), screens: screens)
        == 1)
    #expect(
      HelperPanelPlacement.holding(
        CGRect(x: 300, y: 200, width: 715, height: 600), screens: screens)
        == 0)
    // Across the two, mostly on the laptop.
    #expect(
      HelperPanelPlacement.holding(
        CGRect(x: 300, y: 500, width: 715, height: 600), screens: screens)
        == 0)
    #expect(
      HelperPanelPlacement.holding(CGRect(x: -900, y: 0, width: 715, height: 600), screens: screens)
        == nil)
    #expect(HelperPanelPlacement.holding(laptop, screens: []) == nil)

    // The window on the display above: the panel sits right of it on the same display.
    let window = CGRect(x: 2190, y: 1300, width: 740, height: 600)
    let origin = HelperPanelPlacement.origin(
      panel: CGSize(width: 360, height: 80), window: window, visible: above)
    #expect(origin.x == window.maxX + HelperPanelPlacement.gap)
  }

  /// The panel keeps beside the window as it opens and moves, stays where it is while the window
  /// can't be read, and once the person moved it, stays where they put it.
  @Test func thePanelFollowsTheWindowUntilThePersonMovesIt() {
    let placed = CGPoint(x: 4740, y: 1002)
    #expect(
      HelperPanelPlacement.step(
        placed: placed, current: placed, wanted: CGPoint(x: 2942, y: 1560.5))
        == .move(CGPoint(x: 2942, y: 1561)))
    #expect(HelperPanelPlacement.step(placed: placed, current: placed, wanted: nil) == .stay)
    #expect(HelperPanelPlacement.step(placed: placed, current: placed, wanted: placed) == .stay)
    #expect(
      HelperPanelPlacement.step(
        placed: placed, current: CGPoint(x: placed.x + 0.4, y: placed.y), wanted: placed) == .stay)
    #expect(
      HelperPanelPlacement.step(
        placed: placed, current: CGPoint(x: 100, y: 100), wanted: CGPoint(x: 2942, y: 1560))
        == .stop)
  }
}

@MainActor
struct HelperPanelFollowerTests {
  /// The follower shows the panel when the state holds it, once while it stays the same, again
  /// when it changes, and closes it when the state no longer holds it.
  @Test func thePanelFollowsTheState() {
    let panel = RecordingPanel()
    var follower = HelperPanelFollower<String>()

    follower.follow(nil, presenter: panel)
    #expect(panel.shown.isEmpty)
    #expect(panel.closed == 0, "nothing up, nothing to close")

    follower.follow("Drag the app into the list", presenter: panel)
    follower.follow("Drag the app into the list", presenter: panel)
    #expect(panel.shown == ["Drag the app into the list"], "shown once while it stays")
    #expect(follower.shown == "Drag the app into the list")

    follower.follow("Switch it on", presenter: panel)
    #expect(panel.shown.count == 2, "new words reach the panel up")

    follower.follow(nil, presenter: panel)
    #expect(panel.closed == 1, "the state took it out")
    follower.follow(nil, presenter: panel)
    #expect(panel.closed == 1)
    #expect(follower.shown == nil)
  }

  /// A panel that was never shown is not up, and closing it changes nothing.
  @Test func aPanelNeverShownIsNotUp() {
    let panel = FloatingHelperPanel()
    #expect(!panel.isShowing)
    panel.close()
    #expect(!panel.isShowing)
  }
}
