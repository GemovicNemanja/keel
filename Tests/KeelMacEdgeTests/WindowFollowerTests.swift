import AppKit
import SwiftUI
import Testing

@testable import KeelMacEdge

/// A window's canvas: a 40 point title bar, a body of `bodyHeight` points and a 64 point footer.
struct Canvas: View {
  let bodyHeight: CGFloat

  var body: some View {
    VStack(spacing: 0) {
      Color.gray.frame(height: 40)
      Color.red.frame(height: bodyHeight)
      Color.blue.frame(height: 64)
    }
    .frame(width: 560)
  }
}

/// Waits until the main queue has run everything queued before this call.
@MainActor
func nextTurn() async {
  await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
    DispatchQueue.main.async { done.resume() }
  }
}

/// The follower and its windows. Every window is made deferred and never ordered, so none reaches
/// the window server or the screen, and the app is never activated.
@MainActor
struct WindowFollowerTests {
  private let bounds = WindowBounds(tallest: 800, margin: 20, cascade: 40)
  private let surfaces = [
    WindowSurface(key: "first"), WindowSurface(key: "second"),
    WindowSurface(key: "question", controls: false, closesWithItsView: true),
  ]

  /// A follower whose arrivals are noted by surface key, with its own keeper.
  private final class Recorder {
    var arrivals: [(key: String, arrival: WindowArrival)] = []
    var windows: [String: NSWindow] = [:]
  }

  private func follower(_ recorder: Recorder, front: WindowFront = WindowFront())
    -> WindowFollower
  {
    WindowFollower(
      surfaces: surfaces, bounds: bounds, front: front, deferred: true,
      bring: { window, arrival in
        guard let window = window as? NSWindow, let key = window.identifier?.rawValue else {
          return
        }
        recorder.arrivals.append((key, arrival))
        recorder.windows[key] = window
      })
  }

  private func view(
    _ title: String, close: (@MainActor () -> Void)? = nil,
    becameKey: (@MainActor () -> Void)? = nil
  ) -> WindowView {
    WindowView(
      title: title, content: AnyView(Canvas(bodyHeight: 100)), close: close, becameKey: becameKey)
  }

  private func closeEach(_ recorder: Recorder) {
    for window in recorder.windows.values {
      window.delegate = nil
      window.close()
    }
  }

  // MARK: The step each snapshot takes

  /// Each window shows while the snapshot holds its view, and once the view is gone it closes only
  /// when the snapshot names it closed: one without the view and without the close leaves the
  /// window showing what it last showed. A surface that closes with its view closes then.
  @Test func aWindowClosesOnlyWhenTheSnapshotSaysThePersonClosedIt() {
    for surface in surfaces {
      let other = surface.key == "first" ? "second" : "first"
      let step = { (hasView: Bool, isOpen: Bool, closed: [String]) in
        WindowFollower.step(of: surface, hasView: hasView, isOpen: isOpen, closed: closed)
      }
      #expect(step(true, false, []) == .show, "\(surface.key)")
      #expect(step(true, true, []) == .show, "\(surface.key)")
      #expect(step(true, true, [surface.key]) == .show, "\(surface.key): opened again, it stays")
      #expect(step(false, false, [surface.key]) == WindowStep.none, "\(surface.key)")
      #expect(step(false, true, [surface.key]) == .close, "\(surface.key): its close closes it")
      let alone: WindowStep = surface.closesWithItsView ? .close : .keep
      #expect(step(false, true, []) == alone, "\(surface.key): a missing view alone closes nothing")
      #expect(step(false, true, [other]) == alone, "\(surface.key): another's close leaves it")
    }
  }

  // MARK: Following snapshots

  /// One window per surface: a snapshot opens each view's window quietly, a later one draws in the
  /// same window and leaves it where it is, a raise brings it with the keyboard, and a view whose
  /// key names no surface opens nothing.
  @Test func eachSurfaceHasOneWindowThatSnapshotsDrawIn() throws {
    let recorder = Recorder()
    let follower = follower(recorder)
    defer { closeEach(recorder) }
    #expect(!follower.anyOpen)
    follower.follow(WindowSnapshot(views: ["first": view("One"), "stray": view("Stray")]))
    #expect(follower.anyOpen)
    #expect(recorder.arrivals.map(\.key) == ["first"])
    #expect(recorder.arrivals.map(\.arrival) == [.quietly])
    let first = try #require(recorder.windows["first"])
    #expect(first.title == "One")
    #expect(!first.isVisible)

    follower.follow(WindowSnapshot(views: ["first": view("One again"), "second": view("Two")]))
    #expect(recorder.arrivals.map(\.arrival) == [.quietly, .unmoved, .quietly])
    #expect(recorder.windows["first"] === first, "the same window")
    #expect(first.title == "One again")

    follower.follow(
      WindowSnapshot(views: ["first": view("One"), "second": view("Two")], raised: ["second"]))
    #expect(recorder.arrivals.suffix(2).map(\.arrival) == [.unmoved, .withKeyboard])
  }

  /// A window whose view is missing keeps showing until a snapshot names it closed; one that closes
  /// with its view goes with it, and a closed window opens again as a new one.
  @Test func aMissingViewKeepsTheWindowAndTheCloseClosesIt() throws {
    let recorder = Recorder()
    let follower = follower(recorder)
    defer { closeEach(recorder) }
    follower.follow(WindowSnapshot(views: ["first": view("One"), "question": view("Ask")]))
    let first = try #require(recorder.windows["first"])
    follower.follow(WindowSnapshot())
    #expect(follower.anyOpen, "the first window stays")
    #expect(first.delegate === follower)
    follower.follow(WindowSnapshot(closed: ["first"]))
    #expect(!follower.anyOpen)
    #expect(first.delegate == nil, "let go")
    follower.follow(WindowSnapshot(views: ["first": view("One")]))
    #expect(recorder.windows["first"] !== first, "a new window")
    #expect(recorder.arrivals.last?.arrival == .quietly)
  }

  /// The close button sends the view's close and leaves the window open for the snapshot that
  /// closes it; a window showing what it last showed sends the close its view last gave; one with
  /// no close closes at once and is let go.
  @Test func theCloseButtonSendsTheViewsClose() throws {
    let recorder = Recorder()
    let follower = follower(recorder)
    defer { closeEach(recorder) }
    var sent: [String] = []
    follower.follow(
      WindowSnapshot(views: [
        "first": view("One", close: { sent.append("first") }), "second": view("Two"),
      ]))
    let first = try #require(recorder.windows["first"])
    let second = try #require(recorder.windows["second"])
    #expect(!follower.windowShouldClose(first))
    #expect(sent == ["first"])
    follower.follow(WindowSnapshot(views: ["second": view("Two")]))
    #expect(!follower.windowShouldClose(first), "the close its view last gave")
    #expect(sent == ["first", "first"])
    #expect(follower.windowShouldClose(second), "no close: it closes at once")
    follower.follow(WindowSnapshot(closed: ["first"]))
    #expect(!follower.anyOpen)
    #expect(follower.windowShouldClose(first), "a window let go is no longer the follower's")
  }

  /// A window taking the keyboard sends its view's `becameKey`, and nothing once the view is gone.
  @Test func aWindowBecomingKeySendsItsViews() throws {
    let recorder = Recorder()
    let follower = follower(recorder)
    defer { closeEach(recorder) }
    var sent = 0
    follower.follow(WindowSnapshot(views: ["first": view("One", becameKey: { sent += 1 })]))
    let first = try #require(recorder.windows["first"])
    let key = Notification(name: NSWindow.didBecomeKeyNotification, object: first)
    follower.windowDidBecomeKey(key)
    #expect(sent == 1)
    follower.follow(WindowSnapshot())
    follower.windowDidBecomeKey(key)
    #expect(sent == 1, "a window showing what it last showed sends nothing")
  }

  /// A snapshot that shows a system dialog lifts the window it raised above other apps until the
  /// dialog answers; one that shows none lifts nothing.
  @Test func aDialogsSnapshotLiftsTheWindowItRaised() throws {
    let recorder = Recorder()
    let front = WindowFront()
    let follower = follower(recorder, front: front)
    defer { closeEach(recorder) }
    follower.follow(WindowSnapshot(views: ["first": view("One"), "second": view("Two")]))
    let first = try #require(recorder.windows["first"])
    let second = try #require(recorder.windows["second"])
    follower.follow(
      WindowSnapshot(
        views: ["first": view("One"), "second": view("Two")], raised: ["second"]))
    #expect(second.level == .normal, "no dialog, no lift")
    follower.follow(
      WindowSnapshot(
        views: ["first": view("One"), "second": view("Two")], raised: ["second"],
        showsDialog: true))
    #expect(second.level == .floating)
    #expect(first.level == .normal)
    front.answered()
    #expect(second.level == .normal)
  }

  // MARK: The windows it makes

  /// Every window stays on screen while the app isn't active, as a system dialog leaves it, and
  /// outlives its close: no window hides with the app's deactivation, so only the person closes
  /// one. A surface without controls shows none, and no window zooms.
  @Test func noWindowHidesWhenTheAppStopsBeingTheActiveOne() {
    for surface in surfaces {
      let window = WindowFollower.window(
        for: surface, host: NSView(), title: surface.key, deferred: true)
      #expect(!window.hidesOnDeactivate, "\(surface.key) stays when the app is inactive")
      #expect(!(window is NSPanel), "\(surface.key) is a window, not a panel that hides")
      #expect(!window.isReleasedWhenClosed)
      #expect(!window.isVisible, "\(surface.key) is never ordered")
      #expect(window.identifier?.rawValue == surface.key)
      #expect(window.styleMask.contains(.fullSizeContentView))
      #expect(window.titlebarAppearsTransparent && window.titleVisibility == .hidden)
      let close = window.standardWindowButton(.closeButton)
      if surface.controls {
        #expect(close?.isHidden == false, "\(surface.key) shows its controls")
      } else {
        #expect(close == nil || close?.isHidden == true, "\(surface.key) shows none")
      }
      #expect(window.standardWindowButton(.zoomButton)?.isEnabled != true)
      window.close()
    }
  }

  // MARK: Fitting

  @Test func aWindowsHostSaysWhenItsContentsSizeChanges() {
    let host = WindowHost(rootView: AnyView(Text("Output")))
    var changes = 0
    host.contentSizeChanged = { changes += 1 }
    host.invalidateIntrinsicContentSize()
    #expect(changes == 1)
    host.contentSizeChanged = nil
    host.invalidateIntrinsicContentSize()
    #expect(changes == 1, "a window let go of is fitted no more")
  }

  @Test func aWindowWhoseContentChangedSizeIsFittedOnceAtTheNextTurn() async {
    var fitted: [String] = []
    let refits = WindowRefits { fitted.append($0) }
    refits.request("first")
    refits.request("first")
    refits.request("second")
    #expect(fitted == [], "never inside the update that reported the change")
    await nextTurn()
    #expect(fitted.sorted() == ["first", "second"])
    refits.request("first")
    await nextTurn()
    #expect(fitted.filter { $0 == "first" }.count == 2, "a later change is fitted again")
  }

  /// A window opens as tall as its content, and its one root measures each snapshot's content as a
  /// new root view would: the root that lets a snapshot's views animate changes nothing the window
  /// is sized by. The root object stays from snapshot to snapshot.
  @Test func aWindowIsAsTallAsItsContentThroughItsOneRoot() {
    let host = WindowHost(rootView: AnyView(Canvas(bodyHeight: 300)))
    host.safeAreaRegions = []
    let root = ObjectIdentifier(host.content)
    let window = WindowFollower.window(
      for: surfaces[0], host: host, title: "", deferred: true)
    defer { window.close() }
    #expect(window.frame.height == 404, "it opens as tall as its content")
    let plain = NSHostingView(rootView: AnyView(Canvas(bodyHeight: 300)))
    plain.safeAreaRegions = []
    for body: CGFloat in [300, 120, 1200, 300] {
      host.show(AnyView(Canvas(bodyHeight: body)))
      plain.rootView = AnyView(Canvas(bodyHeight: body))
      #expect(abs(host.fittingSize.height - (40 + body + 64)) <= 0.5, "a body of \(body)")
      #expect(host.fittingSize == plain.fittingSize, "as a new root measures a body of \(body)")
    }
    #expect(ObjectIdentifier(host.content) == root, "the root stays")
  }

  /// An open window on the screen takes a new height on the system's animated resize; one opening,
  /// one off the screen, one the person is resizing, one under Reduce Motion and a change under a
  /// point take it at once. With no resize under way, a fit asks for a frame exactly when the
  /// window is new or its size changed.
  @Test func onlyAnOpenWindowOnTheScreenResizesOnTheSystemsAnimation() {
    let from = CGSize(width: 560, height: 404)
    let to = CGSize(width: 560, height: 504)
    let animates = {
      (isNew: Bool, onScreen: Bool, live: Bool, reduce: Bool, from: CGSize, to: CGSize) in
      WindowFollower.animatesResize(
        isNew: isNew, onScreen: onScreen, liveResize: live, reduceMotion: reduce, from: from,
        to: to)
    }
    #expect(animates(false, true, false, false, from, to))
    #expect(animates(false, true, false, false, to, from), "shrinking too")
    #expect(!animates(true, true, false, false, from, to), "opening")
    #expect(!animates(false, false, false, false, from, to), "off the screen")
    #expect(!animates(false, true, true, false, from, to), "the person's resize")
    #expect(!animates(false, true, false, true, from, to), "Reduce Motion")
    #expect(
      !animates(false, true, false, false, from, CGSize(width: 560, height: 404.5)),
      "under a point")
    for (isNew, current, fitted) in [
      (true, from, from), (true, from, to), (false, from, from), (false, from, to),
      (false, to, from),
    ] {
      #expect(
        WindowFollower.resizes(isNew: isNew, current: current, fitted: fitted, resizingTo: nil)
          == (isNew || fitted != current), "\(isNew) \(current) \(fitted)")
    }
  }

  /// The frames an animated resize passes through change nothing the window is fitted to, so a fit
  /// they bring asks for nothing and the resize can't feed itself; a new size takes over. A window
  /// off the screen takes an animated frame at once, so the steps are put here by hand.
  @Test func aResizesOwnFramesAskForNoFit() {
    let host = WindowHost(rootView: AnyView(Canvas(bodyHeight: 300)))
    host.safeAreaRegions = []
    let window = WindowFollower.window(
      for: surfaces[0], host: host, title: "", deferred: true)
    defer { window.close() }
    window.setFrame(CGRect(x: 0, y: 0, width: 560, height: 404), display: true, animate: true)
    #expect(window.frame.height == 404)
    host.show(AnyView(Canvas(bodyHeight: 400)))
    let target = CGSize(width: 560, height: host.fittingSize.height)
    #expect(target.height == 504)
    var fits = 0
    for height in stride(from: CGFloat(404), through: 504, by: 10) {
      window.setFrame(CGRect(x: 0, y: 0, width: 560, height: height), display: true)
      window.layoutIfNeeded()
      #expect(abs(host.fittingSize.height - target.height) <= 0.5, "fitted the same at \(height)")
      let asks = WindowFollower.resizes(
        isNew: false, current: window.frame.size, fitted: target, resizingTo: target)
      if asks { fits += 1 }
    }
    #expect(fits == 0, "no fit asked for while the window is on its way")
    #expect(
      !WindowFollower.resizes(isNew: false, current: target, fitted: target, resizingTo: nil),
      "nor once it is there")
    #expect(
      WindowFollower.resizes(
        isNew: false, current: CGSize(width: 560, height: 450),
        fitted: CGSize(width: 560, height: 404), resizingTo: target),
      "a new size takes over")
  }
}
