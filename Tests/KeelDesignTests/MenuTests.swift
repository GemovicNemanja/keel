import AppKit
import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// A menu of `rows` section rows under a head, with a Settings and a Quit foot row, `width` 368
/// wide and no taller than `tallest`.
@MainActor
func sampleMenu(rows: Int, tallest: CGFloat?, tokens: DesignTokens? = nil) -> some View {
  let keys = (0..<rows).map { "row-\($0)" } + ["group", "settings", "quit"]
  return KeelMenu(
    width: 368, tallest: tallest, rows: keys, showsSections: rows > 0, press: { _ in }
  ) {
    KeelMenuHead("Menu", notes: ["A note under the head."]) {
      Text(verbatim: "Menu").keelType(.heading, weight: .semibold)
    }
  } sections: { focus in
    KeelMenuSection(ruled: false) {
      KeelMenuSectionLabel("Section \u{b7} \(rows)")
      ForEach(0..<rows, id: \.self) { index in
        KeelMenuRow("row-\(index)", focus: focus, hovers: true, action: {}) {
          KeelMenuTileRow(
            "Row \(index)", detail: "Its detail",
            tile: KeelMenuTile(.file, fill: .gray.opacity(0.2), ink: .primary))
        }
      }
    }
    KeelMenuSection(ruled: true) {
      KeelMenuRowGroup {
        KeelMenuRow("group", focus: focus, action: {}) { KeelListRow("A row with a button") }
      } trailing: {
        KeelIconButton(.square, label: "Stop") {}
      } question: {
        KeelNotice("A question asked in place, under its row.", tone: .warn)
      }
    }
  } foot: { focus in
    KeelMenuRow(
      "settings", focus: focus, shortcut: KeyboardShortcut(",", modifiers: .command), action: {}
    ) {
      KeelMenuFootRow("Settings", glyph: .settings, shortcut: "\u{2318},")
    }
    KeelMenuControlRow("Appearance", glyph: .contrast) {
      KeelSegmentedSwitch("Appearance", selection: .constant("Auto"), options: ["Auto", "Light"]) {
        $0
      }
    }
    KeelMenuRow("quit", focus: focus, action: {}) {
      KeelMenuFootRow("Quit", glyph: .logOut, detail: "3")
    }
  }
  .environment(\.keelTokens, tokens ?? DesignResolver.resolve(nil).design.tokens(.light))
}

/// Every scroll view under `view`.
@MainActor
func scrollViews(in view: NSView) -> [NSScrollView] {
  view.subviews.flatMap { subview in
    (subview as? NSScrollView).map { [$0] } ?? scrollViews(in: subview)
  }
}

/// Whether two measures agree to within the pixel grid's rounding.
func close(_ measured: Double, _ expected: Double) -> Bool { abs(measured - expected) < 0.02 }

/// Waits for the main queue's next turn.
func nextTurn() async {
  await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
    DispatchQueue.main.async { done.resume() }
  }
}

@Suite struct MenuKeyboard {
  @Test func theArrowKeysStepBetweenTheRowsAndStopAtTheEnds() {
    let keys = ["a", "b", "c"]
    #expect(MenuKeys.next(in: keys, from: nil, by: 1) == "a", "down from no row, the first")
    #expect(MenuKeys.next(in: keys, from: nil, by: -1) == "c", "up from no row, the last")
    #expect(MenuKeys.next(in: keys, from: "a", by: 1) == "b")
    #expect(MenuKeys.next(in: keys, from: "b", by: -1) == "a")
    #expect(MenuKeys.next(in: keys, from: "c", by: 1) == "c", "the last row stays")
    #expect(MenuKeys.next(in: keys, from: "a", by: -1) == "a", "the first row stays")
    #expect(MenuKeys.next(in: keys, from: "gone", by: 1) == "a", "a row that went is no row")
    #expect(MenuKeys.next(in: keys, from: "gone", by: -1) == "c")
    #expect(MenuKeys.next(in: [String](), from: nil, by: 1) == nil, "no rows, no step")
  }

  @Test func theMenuStopsAtItsOwnBoundOrTheLowestScreensLessItsMargins() {
    let laptop = CGRect(x: 0, y: 0, width: 1512, height: 949)
    let roomy = CGRect(x: 0, y: 0, width: 2560, height: 1415)
    let low = CGRect(x: 0, y: 0, width: 1280, height: 700)
    #expect(KeelMenuBound.tallest(screens: [roomy], bound: 720, margin: 20) == 720)
    #expect(KeelMenuBound.tallest(screens: [low], bound: 720, margin: 20) == 660)
    let short = CGRect(x: 0, y: 0, width: 1024, height: 600)
    #expect(KeelMenuBound.tallest(screens: [laptop, short], bound: 720, margin: 20) == 560)
    #expect(KeelMenuBound.tallest(screens: [], bound: 720, margin: 20) == 720)
    #expect(
      KeelMenuBound.tallest(
        screens: [CGRect(x: 0, y: 0, width: 10, height: 30)], bound: 720, margin: 20) == 0)
  }

  /// The menu's panel becoming key, as it opens, and resigning it, as it closes, each end the
  /// keyboard's place in the menu, on the turn after; another window's do not. The panel is a
  /// stand-in object, so no window is made.
  @MainActor @Test func theMenuEndsItsFocusEachTimeItsPanelOpensOrCloses() async {
    var ended = 0
    let watcher = MenuOpeningsView(ended: { ended += 1 }, panel: nil)
    let panel = NSObject()
    let other = NSObject()
    watcher.watched = panel
    for name in MenuOpeningsView.names {
      NotificationCenter.default.post(name: name, object: other)
    }
    NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: panel)
    #expect(ended == 0, "the focus ends after AppKit restores the panel's first responder")
    await nextTurn()
    #expect(ended == 1, "opening the panel ends the focus, and another window's notice doesn't")
    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: panel)
    await nextTurn()
    #expect(ended == 2, "closing the panel ends the focus")
    watcher.watched = nil
    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: panel)
    await nextTurn()
    #expect(ended == 2, "a view out of its panel watches nothing")
  }
}

@MainActor @Suite struct MenuLayout {
  static let laptop = CGRect(x: 0, y: 0, width: 1512, height: 949)

  func host(_ view: some View) -> NSHostingView<AnyView> {
    let host = NSHostingView(rootView: AnyView(view))
    host.appearance = NSAppearance(named: .aqua)
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    host.layoutSubtreeIfNeeded()
    return host
  }

  @Test func theMenuStopsAtItsBoundWithItsHeadAndFootInPlace() {
    let tallest = KeelMenuBound.tallest(screens: [Self.laptop], bound: 720, margin: 20)
    let crowded = host(sampleMenu(rows: 40, tallest: tallest))
    let bare = host(sampleMenu(rows: 0, tallest: tallest))
    #expect(crowded.frame.height == tallest, "the crowded menu stops at its bound")
    #expect(crowded.frame.width == 368)
    let scrolls = scrollViews(in: crowded).filter(\.hasVerticalScroller)
    #expect(scrolls.count == 1, "its sections scroll as one")
    #expect(scrollViews(in: bare).isEmpty)
    // The head and the foot keep their whole height, as a menu with no sections draws them, and
    // the sections alone give way: the scroll is what is left, less the foot's rule.
    let scroll = scrolls.first?.frame.height ?? 0
    #expect(abs(scroll + bare.frame.height + 1 - crowded.frame.height) <= 1)
    // A menu with room for its rows draws them whole.
    let few = host(sampleMenu(rows: 3, tallest: tallest))
    #expect(few.frame.height < tallest)
    #expect(scrollViews(in: few).isEmpty)
    // A short screen stops the same menu at the lower bound it leaves, its sections scrolling.
    let short = CGRect(x: 0, y: 70, width: 1024, height: few.frame.height - 10)
    let lower = KeelMenuBound.tallest(screens: [Self.laptop, short], bound: 720, margin: 20)
    let fewOnShort = host(sampleMenu(rows: 3, tallest: lower))
    #expect(fewOnShort.frame.height == lower, "the menu stops at the lowest screen's bound")
    #expect(scrollViews(in: fewOnShort).filter(\.hasVerticalScroller).count == 1)
  }

  /// The menu bar's panel keeps the size the menu was first laid out at and grows only to the
  /// least its content needs. Rows that arrive after that still get their whole height: the
  /// menu needs as much at any height it is offered, so a stand-in for the panel that would
  /// rather keep its height grows to it. A crowded menu needs its bound and no more, and a menu
  /// whose rows went shrinks back.
  @Test func aMenuThatGainsRowsAfterItWasLaidOutGrowsToShowThem() {
    let tallest = KeelMenuBound.tallest(screens: [Self.laptop], bound: 720, margin: 20)
    let bare = AnyView(sampleMenu(rows: 0, tallest: tallest))
    let some = AnyView(sampleMenu(rows: 1, tallest: tallest))
    let whole = NSHostingView(rootView: some).fittingSize.height

    let host = NSHostingView(rootView: bare)
    host.translatesAutoresizingMaskIntoConstraints = false
    let panel = NSView()
    panel.addSubview(host)
    let kept = panel.heightAnchor.constraint(equalToConstant: host.fittingSize.height)
    kept.priority = .windowSizeStayPut
    NSLayoutConstraint.activate([
      host.topAnchor.constraint(equalTo: panel.topAnchor),
      host.bottomAnchor.constraint(equalTo: panel.bottomAnchor),
      host.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
      host.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
      kept,
    ])
    let before = panel.fittingSize.height
    #expect(before < whole)

    host.rootView = some
    panel.frame = NSRect(origin: .zero, size: panel.fittingSize)
    panel.layoutSubtreeIfNeeded()
    #expect(abs(panel.frame.height - whole) <= 0.5, "the panel grows to the new row")
    #expect(scrollViews(in: host).isEmpty, "the row is drawn whole")

    let controller = NSHostingController(rootView: some)
    for offered in [0, before, whole + 200] {
      let height = controller.sizeThatFits(in: CGSize(width: 368, height: offered)).height
      #expect(abs(height - whole) <= 0.5, "offered \(offered)")
    }
    let crowding = NSHostingController(rootView: AnyView(sampleMenu(rows: 40, tallest: tallest)))
    for offered in [0, before, tallest + 200] {
      let height = crowding.sizeThatFits(in: CGSize(width: 368, height: offered)).height
      #expect(abs(height - tallest) <= 0.5, "crowded, offered \(offered)")
    }

    host.rootView = bare
    kept.constant = whole
    #expect(abs(panel.fittingSize.height - before) <= 0.5, "a menu whose rows went shrinks back")
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func theMenusPartsAreTheirLinesAndSpaceSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    func hundredths(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    func size(_ view: some View) -> CGSize {
      let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
      return CGSize(
        width: (size.width * 100).rounded() / 100, height: (size.height * 100).rounded() / 100)
    }
    let foot = size(KeelMenuFootRow("Settings"))
    #expect(close(foot.height, tokens.line(.body) + 2 * space.s8))
    let led = size(KeelMenuFootRow("Settings", glyph: .settings))
    #expect(led.height == foot.height, "the glyph is as tall as the label's line")
    #expect(close(hundredths(led.width - foot.width), tokens.line(.body) + space.s10))
    let label = size(KeelMenuSectionLabel("Section")).height
    #expect(close(label, tokens.line(.section, weight: .medium) + space.s4 + space.s6))
    let head = size(
      KeelMenuHead("Menu", notes: ["A note."]) { Text(verbatim: "Menu").keelType(.body) }
    ).height
    #expect(close(head, tokens.line(.body) + space.s6 + tokens.line(.caption) + 2 * space.s12))
    // A menu with no sections: the head over its rule, then the foot rows in their padding,
    // with no second rule.
    let bare = NSHostingView(rootView: sampleMenu(rows: 0, tallest: nil, tokens: tokens))
    let headAlone = size(
      KeelMenuHead("Menu", notes: ["A note under the head."]) {
        Text(verbatim: "Menu").keelType(.heading, weight: .semibold)
      }
    ).height
    let control = size(
      KeelMenuControlRow("Appearance", glyph: .contrast) {
        KeelSegmentedSwitch(
          "Appearance", selection: .constant("Auto"), options: ["Auto", "Light"]
        ) { $0 }
      }
    ).height
    let expected = headAlone + 1 + 2 * foot.height + control + 2 * space.s8
    #expect(close(bare.fittingSize.height, expected), "\(bare.fittingSize.height) \(expected)")
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func theMenusRowsAreTheirLinesAndSpaceSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    func hundredths(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    func size(_ view: some View) -> CGSize {
      let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
      return CGSize(width: hundredths(size.width), height: hundredths(size.height))
    }
    let tile = size(KeelMenuTile(.file, fill: .gray, ink: .white))
    #expect(close(tile.width, 20 + 2 * space.s4) && close(tile.height, tile.width))
    let drawn = size(KeelMenuTile(drawing: KeelGlyph.key.drawing, fill: .gray, ink: .white))
    #expect(close(drawn.width, tile.width) && close(drawn.height, tile.height))
    let row = size(
      KeelMenuTileRow(
        "Title", detail: "Detail", tile: KeelMenuTile(.file, fill: .gray, ink: .white)))
    let words = tokens.line(.body, weight: .medium) + tokens.line(.caption)
    #expect(close(row.height, max(words, tile.height) + 2 * space.s8))
    let control = size(
      KeelMenuControlRow("Appearance", glyph: .contrast) {
        Color.clear.frame(width: 40, height: 10)
      }
    ).height
    #expect(
      close(control, tokens.line(.body) + 2 * space.s8),
      "a short control keeps the foot row's height")
    let tall = size(
      KeelMenuControlRow("Appearance") { Color.clear.frame(width: 40, height: 60) }
    ).height
    #expect(close(tall, 60 + 2 * space.s4), "a tall one sets the row's")
    let section = size(KeelMenuSection(ruled: false) { Color.clear.frame(width: 10, height: 10) })
    let ruled = size(KeelMenuSection(ruled: true) { Color.clear.frame(width: 10, height: 10) })
    #expect(close(section.height, 10 + 2 * space.s8))
    #expect(close(ruled.height, section.height + 1))
    let group = size(
      KeelMenuRowGroup {
        Color.clear.frame(width: 10, height: 20)
      } trailing: {
        Color.clear.frame(width: 10, height: 10)
      } question: {
        Color.clear.frame(width: 10, height: 30)
      })
    #expect(close(group.height, 20 + space.s8 + 30))
    #expect(close(group.width, 20 + space.s10))
    let asksNothing = size(
      KeelMenuRowGroup {
        Color.clear.frame(width: 10, height: 20)
      } trailing: {
        Color.clear.frame(width: 10, height: 10)
      })
    #expect(close(asksNothing.height, 20))
  }

  @Test func aRowIsFilledUnderTheKeyboardAndUnderThePointerOnlyWhenItHovers() {
    typealias Row = KeelMenuRow<String, EmptyView>
    #expect(Row.filled(focused: true, hovering: false, hovers: false))
    #expect(!Row.filled(focused: false, hovering: true, hovers: false))
    #expect(Row.filled(focused: false, hovering: true, hovers: true))
    #expect(!Row.filled(focused: false, hovering: false, hovers: true))
  }

  /// The sections are one column: each section the app gives adds its whole height.
  @Test func theSectionsStackInOneColumn() {
    let press: (Int) -> Void = { _ in }
    func menu(_ sections: Bool) -> some View {
      KeelMenu(width: 200, tallest: nil, rows: [Int](), showsSections: sections, press: press) {
        Color.clear.frame(height: 10)
      } sections: { _ in
        Color.clear.frame(height: 20)
        Color.clear.frame(height: 30)
      } foot: { _ in
        Color.clear.frame(height: 10)
      }
    }
    let without = NSHostingView(rootView: menu(false)).fittingSize.height
    let with = NSHostingView(rootView: menu(true)).fittingSize.height
    #expect(close(with - without, 20 + 30 + 1), "both sections and the foot's rule")
  }

  @Test func aRuleAddsItsLineOnlyWhenShown() {
    let box = Color.clear.frame(width: 10, height: 10)
    #expect(NSHostingView(rootView: box.keelRule(.top)).fittingSize.height == 11)
    #expect(NSHostingView(rootView: box.keelRule(.top, shown: false)).fittingSize.height == 10)
    #expect(NSHostingView(rootView: box.keelRule(.leading)).fittingSize.width == 11)
  }
}

/// The whole-label button style draws exactly as the platform's plain one, so a row's empty
/// space can take the click without changing its look. A click itself does not reach a view
/// that is never in a window, so where the button answers is the consumer's walk; what a test can
/// hold is the look and the rule.
@MainActor @Suite struct RowButtons {
  func row<S: PrimitiveButtonStyle>(_ style: S) -> some View {
    Button {
    } label: {
      HStack {
        Text(verbatim: "Row")
        Spacer()
        Text(verbatim: "3")
      }
    }
    .buttonStyle(style)
    .frame(width: 300, height: 30)
  }

  @Test func theWholeLabelStyleDrawsAsThePlainOne() throws {
    let plain = try OffscreenRenderer.render(row(.plain), appearance: .light)
    #expect(plain.distinctColors > 1, "the row draws something")
    let whole = try OffscreenRenderer.render(row(.wholeLabel), appearance: .light)
    #expect(whole.png == plain.png)
  }

  /// A plain button with a label of its own (`Button {`, `Button(action:`) answers only where
  /// that label draws, so every one in Keel's sources takes the whole-label style; one with a
  /// title (`Button("Cancel")`) is its text, and a click between its letters is the platform's
  /// own behavior. A menu drawn plain gives its label a whole hit shape instead.
  @Test func everyPlainButtonWithALabelOfItsOwnTakesTheWholeLabelStyle() throws {
    let folder = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/KeelDesign", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
      .filter { $0.hasSuffix(".swift") && $0 != "Buttons.swift" }
    #expect(!files.isEmpty)
    for name in files {
      let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
      var button: String?
      var shaped = false
      for line in text.components(separatedBy: .newlines) {
        if line.contains("Button {") || line.contains("Button(") || line.contains("Menu {") {
          button = line.trimmingCharacters(in: .whitespaces)
          shaped = false
        }
        if line.contains(".contentShape(") { shaped = true }
        guard line.contains(".buttonStyle(.plain)") else { continue }
        let opener = try #require(button, "\(name): a plain style with no button before it")
        if opener.contains("Menu {") {
          #expect(shaped, "\(name): a menu drawn plain gives its label a whole hit shape")
          continue
        }
        let titled =
          opener.contains("Button(") && !opener.contains("Button(action:")
          && !opener.contains("Button(role:")
        #expect(titled, "\(name): `\(opener)` draws a label of its own, so it takes .wholeLabel")
      }
    }
  }
}
