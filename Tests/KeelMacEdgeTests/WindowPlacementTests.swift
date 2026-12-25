import AppKit
import Testing

@testable import KeelMacEdge

/// Where a window goes, on invented screens: frames are computed, no window is made.
struct WindowPlacementTests {
  /// A laptop's visible frame under the menu bar, and a larger display above and to its right.
  static let laptop = CGRect(x: 0, y: 0, width: 1512, height: 949)
  static let external = CGRect(x: 897, y: 982, width: 1920, height: 1050)
  static let bounds = WindowBounds(tallest: 800, margin: 20, cascade: 40)

  private func frame(
    _ width: CGFloat, _ height: CGFloat, current: CGRect? = nil, visible: CGRect = laptop,
    others: [CGRect] = []
  ) -> CGRect {
    WindowPlacement.frame(
      content: CGSize(width: width, height: height), current: current, visible: visible,
      others: others, bounds: Self.bounds)
  }

  @Test func aWindowStopsAtItsBoundAndNeverAtTheWholeScreen() {
    let roomy = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let low = CGRect(x: 0, y: 0, width: 1280, height: 700)
    #expect(WindowPlacement.tallest(visible: nil, bounds: Self.bounds) == 800)
    #expect(WindowPlacement.tallest(visible: Self.laptop, bounds: Self.bounds) == 800)
    #expect(WindowPlacement.tallest(visible: roomy, bounds: Self.bounds) == 800)
    #expect(WindowPlacement.tallest(visible: low, bounds: Self.bounds) == 660)
    let tiny = CGRect(x: 0, y: 0, width: 300, height: 30)
    #expect(WindowPlacement.tallest(visible: tiny, bounds: Self.bounds) == 0, "never negative")
  }

  @Test func aWindowTallerThanTheScreenStopsInsideIt() {
    let placed = frame(640, 1629)
    #expect(placed.size == CGSize(width: 640, height: 800))
    #expect(Self.laptop.contains(placed))
    // Centred across, a quarter of the spare room above it.
    #expect(placed.midX == Self.laptop.midX)
    #expect(abs((Self.laptop.maxY - placed.maxY) - ((949 - 800) / 4 as CGFloat)) <= 1)
    // An open window as tall as the screen once was shrinks to the bound inside it.
    let open = frame(640, 1629, current: CGRect(x: 436, y: -100, width: 640, height: 1050))
    #expect(open.height == 800)
    #expect(Self.laptop.contains(open))
  }

  @Test func aWindowGrowingNearTheBottomMovesUp() {
    let current = CGRect(x: 100, y: 40, width: 560, height: 200)
    // It keeps its top while it has room.
    #expect(frame(560, 230, current: current) == CGRect(x: 100, y: 10, width: 560, height: 230))
    // Grown past the bottom, it moves up as far as it must.
    let grown = frame(560, 900, current: current)
    #expect(grown == CGRect(x: 100, y: 0, width: 560, height: 800))
    // Shrinking keeps the top.
    #expect(frame(560, 120, current: current).maxY == current.maxY)
    // A window dragged past the top or a side comes back inside.
    let dragged = frame(560, 300, current: CGRect(x: 1400, y: 900, width: 560, height: 300))
    #expect(Self.laptop.contains(dragged))
    #expect(dragged.maxX == Self.laptop.maxX)
  }

  @Test func aSmallScreenKeepsItsMargins() {
    let small = CGRect(x: 0, y: 0, width: 1024, height: 560)
    let placed = frame(720, 1000, visible: small)
    #expect(placed == CGRect(x: 152, y: 20, width: 720, height: 520))
    #expect(small.contains(placed.insetBy(dx: 0, dy: -Self.bounds.margin)))
  }

  @Test func aWindowOnASecondScreenStaysOnIt() {
    let new = frame(640, 1629, visible: Self.external)
    #expect(new.height == 800)
    #expect(Self.external.contains(new))
    #expect(new.midX == Self.external.midX)
    // An open window near the second screen's bottom keeps its top, or moves up onto it.
    let open = CGRect(x: 1000, y: 1000, width: 640, height: 300)
    let grown = frame(640, 600, current: open, visible: Self.external)
    #expect(grown == CGRect(x: 1000, y: 982, width: 640, height: 600))
  }

  /// A new window that would open over one of the app's open windows cascades from it, a title
  /// bar's height right and down, so the two title bars, their controls and their edges never
  /// coincide; past another open window's corner it steps again, at the screen's edge it steps
  /// left and up instead, and a window over nothing still opens centred.
  @Test func aNewWindowCascadesFromAnOpenOneItWouldCover() {
    let first = frame(640, 600)
    let alone = frame(560, 500)
    #expect(alone.midX == Self.laptop.midX, "with nothing open it opens centred")

    let second = frame(560, 500, others: [first])
    #expect(second.minX == first.minX + 40)
    #expect(second.maxY == first.maxY - 40)
    #expect(Self.laptop.contains(second))

    // A third steps past both corners.
    let third = frame(560, 400, others: [second, first])
    #expect(third.minX == second.minX + 40)
    #expect(third.maxY == second.maxY - 40)

    // An open window against the screen's right edge, where a step right has no room: the step
    // goes left and up.
    let corner = CGRect(x: Self.laptop.maxX - 600, y: 0, width: 600, height: 900)
    let beside = frame(600, 700, others: [corner])
    #expect(beside.minX == corner.minX - 40)
    #expect(beside.maxY == corner.maxY + 40)
    #expect(Self.laptop.contains(beside))

    // A window open elsewhere, which the centred frame doesn't cover, moves nothing.
    #expect(frame(560, 500, others: [CGRect(x: 0, y: 0, width: 300, height: 200)]) == alone)
    // An open window keeps its place whatever else is open.
    #expect(frame(640, 600, current: first, others: [second]) == first)
  }

  /// With no room either way, the first step is kept, inside the screen.
  @Test func aCascadeWithNoRoomKeepsItsFirstStepInsideTheScreen() {
    let whole = CGRect(x: 0, y: 0, width: 1512, height: 949)
    let placed = frame(1512, 800, others: [whole])
    #expect(Self.laptop.contains(placed))
    #expect(placed.size == CGSize(width: 1512, height: 800))
  }

  /// A window the person opens from another opens on that window's screen, even while the system
  /// ranks another display first; a window the app opens by itself, and one no press opened,
  /// opens on the screen the person is working on.
  @Test func aWindowThePersonOpensFromAnotherOpensOnThatWindowsScreen() throws {
    let opening = { (arrival: WindowArrival, origin: CGRect?) in
      WindowPlacement.opening(arrival, origin: origin, main: Self.external)
    }
    #expect(opening(.withKeyboard, Self.laptop) == Self.laptop)
    #expect(opening(.withKeyboard, nil) == Self.external)
    #expect(opening(.quietly, Self.laptop) == Self.external)
    #expect(opening(.unmoved, Self.laptop) == Self.external)
    let screen = try #require(opening(.withKeyboard, Self.laptop))
    #expect(Self.laptop.contains(frame(560, 700, visible: screen)))
  }

  /// An action's window is that of the press or key AppKit is handling as the view sends it; an
  /// event the app handled before, as when a notification or a link sends an action later, or one
  /// that is no press, names no window.
  @Test @MainActor func anActionsWindowIsThatOfThePressBeingHandled() {
    let fresh = ActionOrigin.fresh
    #expect(ActionOrigin.isPress(.leftMouseUp, at: 100, now: 100.05))
    #expect(ActionOrigin.isPress(.keyDown, at: 100, now: 100))
    #expect(ActionOrigin.isPress(.rightMouseUp, at: 100, now: 100 + fresh))
    #expect(!ActionOrigin.isPress(.leftMouseUp, at: 100, now: 100 + fresh + 0.1))
    #expect(!ActionOrigin.isPress(.leftMouseUp, at: 101, now: 100))
    #expect(!ActionOrigin.isPress(.mouseMoved, at: 100, now: 100))
    #expect(!ActionOrigin.isPress(.appKitDefined, at: 100, now: 100))
    #expect(ActionOrigin.window(of: nil) == nil)
    let old = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 10, windowNumber: 0,
      context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false,
      keyCode: 0)
    #expect(ActionOrigin.window(of: old, now: 10 + fresh + 1) == nil)
  }
}
