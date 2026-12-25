import AppKit
import SwiftUI
import Testing

@testable import KeelSnapshots

/// A table of red cells, as AppKit draws lists, which makes its rows only as a window shows them.
@MainActor
private final class RedRows: NSObject, NSTableViewDataSource, NSTableViewDelegate {
  func numberOfRows(in tableView: NSTableView) -> Int { 3 }

  func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
    RedCell()
  }
}

private final class RedCell: NSView {
  override func draw(_ dirtyRect: NSRect) {
    NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
    bounds.fill()
  }
}

@MainActor
private struct Table: NSViewRepresentable {
  let rows: RedRows

  func makeNSView(context: Context) -> NSTableView {
    let table = NSTableView()
    table.addTableColumn(NSTableColumn(identifier: .init("only")))
    table.headerView = nil
    table.rowHeight = 10
    table.dataSource = rows
    table.delegate = rows
    return table
  }

  func updateNSView(_ table: NSTableView, context: Context) {}
}

/// A clock and run loop the test moves by hand.
@MainActor
private final class Clock {
  var now: TimeInterval = 100
}

@MainActor @Suite struct Harness {
  @Test func aTableMakesItsRowsBeforeItIsDrawn() throws {
    let rows = RedRows()
    // Laid out alone, with no window, the table has made no row.
    let bare = NSHostingView(rootView: Table(rows: rows).frame(width: 40, height: 40))
    bare.frame = NSRect(x: 0, y: 0, width: 40, height: 40)
    bare.layoutSubtreeIfNeeded()
    let unsettled = try #require(OffscreenRenderer.tables(in: bare).first)
    #expect(unsettled.view(atColumn: 0, row: 2, makeIfNecessary: false) == nil)
    let host = OffscreenRenderer.host(
      Table(rows: rows).frame(width: 40, height: 40), appearance: .light)
    let table = try #require(OffscreenRenderer.tables(in: host).first)
    #expect(table.view(atColumn: 0, row: 2, makeIfNecessary: false) != nil)
    let snapshot = try OffscreenRenderer.draw(host)
    let scale = snapshot.pixelsWide / 40
    #expect(snapshot.pixel(x: 30 * scale, y: 25 * scale)?.prefix(3) == [255, 0, 0])
    let turned = try OffscreenRenderer.render(
      Table(rows: rows).frame(width: 40, height: 40), appearance: .dark, turnRunLoop: true)
    #expect(turned.pixelsWide == snapshot.pixelsWide)
  }

  @Test func anImageInAnotherSpaceReadsBackInSRGB() throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    let context = try #require(
      CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue))
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    let snapshot = try Snapshot(try #require(context.makeImage()))
    #expect(snapshot.pixel(x: 1, y: 1) == [255, 255, 255, 255])
  }

  /// A surface over the backdrop with room round it, its shadow below it and never under it.
  @Test func theStageLeavesRoomRoundTheSurfaceAndCastsItsShadow() throws {
    let surface = CGSize(width: 120, height: 60)
    let shadow = SurfaceShadow(
      color: CGColor(gray: 0, alpha: 0.5), y: 18, blur: 40, corner: 12)
    let backdrop = try #require(
      Backdrop(around: surface, margin: 48, blur: 40, saturation: 1.5, shadow: shadow))
    #expect(backdrop.size == CGSize(width: 216, height: 156))
    #expect(backdrop.margin == 48)
    let cast = try #require(backdrop.shadow)
    let shade = try Snapshot(cast)
    let scale = Int(Backdrop.scale)
    #expect(shade.pixel(x: 100 * scale, y: 70 * scale)?.last == 0, "nothing under the surface")
    #expect((shade.pixel(x: 100 * scale, y: 120 * scale)?.last ?? 0) > 0, "the shadow below it")

    let stage = BackdropStage(backdrop) { Color.white.frame(width: 120, height: 60) }
    let snapshot = try OffscreenRenderer.render(stage, appearance: .light)
    let drawn = snapshot.pixelsWide / 216
    #expect(snapshot.pixel(x: 50 * drawn, y: 50 * drawn) == [255, 255, 255, 255])
    #expect(snapshot.pixel(x: 20 * drawn, y: 20 * drawn) != [255, 255, 255, 255])

    // A backdrop the content fills has no room and no shadow, as before.
    let plain = try #require(Backdrop(size: surface, blur: 40, saturation: 1.5))
    #expect(plain.margin == 0)
    #expect(plain.shadow == nil)
    let bare = try #require(Backdrop(around: surface, margin: 0, blur: 40, saturation: 1.5))
    #expect(bare.size == surface)
    #expect(bare.shadow == nil)
  }

  @Test func aMotionIsDrawnAtSixtyFramesASecondUntilItSettles() {
    let times = MotionTiming.times(lasting: 0.1)
    #expect(times.count == 6)
    #expect(times.first == 1.0 / 60)
    #expect(abs((times.last ?? 0) - 0.1) < 1e-9)
    #expect(MotionTiming.times(lasting: 0) == [1.0 / 60])
    #expect(MotionTiming.times(lasting: 0.05, rate: 120).count == 6)
    let spring = Spring(duration: 0.3, bounce: 0)
    let frames = MotionTiming.times(spring)
    #expect(frames.count == Int((spring.settlingDuration * 60).rounded(.up)))
    #expect(MotionTiming.progress(spring, at: 0) == 0)
    #expect(abs(MotionTiming.progress(spring, at: spring.settlingDuration) - 1) < 0.01)
    #expect(MotionTiming.progress(.linear, at: 0.06, lasting: 0.12) == 0.5)
    #expect(MotionTiming.progress(.easeOut, at: 1, lasting: 0.12) == 1)
    #expect(MotionTiming.progress(.easeOut, at: -1, lasting: 0.12) == 0)
    #expect(MotionTiming.progress(.easeOut, at: 0, lasting: 0) == 1)
    #expect(MotionTiming.progress(.easeOut, at: 0.03, lasting: 0.12) > 0.25)
  }

  @Test func aClipWritesItsFramesInOrderAndCountsWithoutAFolder() throws {
    let output = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-motion-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: output) }
    let frame = try OffscreenRenderer.render(
      Color.red, size: CGSize(width: 4, height: 4), appearance: .light)
    let first = try MotionClip("press-light", in: output)
    try first.hold(frame, frames: 5)
    let clip = try MotionClip("press-light", in: output)
    try clip.add(frame)
    try clip.hold(frame, frames: 2)
    try clip.hold(frame, frames: -1)
    #expect(clip.count == 3)
    let folder = try #require(clip.folder)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    #expect(files == ["frame-000.png", "frame-001.png", "frame-002.png"], "the earlier run's go")
    #expect(try Data(contentsOf: folder.appendingPathComponent("frame-002.png")) == frame.png)
    let counted = try MotionClip("press-dark", in: nil)
    try counted.hold(frame, frames: 4)
    #expect(counted.count == 4)
    #expect(counted.folder == nil)
  }

  /// The recorder draws as the injected clock moves, at most twice the clip's rate in the motion's
  /// own time, and lays the drawings at the clip's rate.
  @Test func aLiveMotionIsDrawnByItsOwnTime() throws {
    let clock = Clock()
    var height: CGFloat = 100
    let view = OffscreenRenderer.host(
      Color.green.frame(width: 20, height: 10), appearance: .light)
    let recorder = LiveFrameRecorder(
      view: view, frame: { CGRect(x: 0, y: 0, width: 200, height: height) }, slowed: 2,
      now: { clock.now }, turn: { clock.now += 1.0 / 240 })
    var steps = 0
    recorder.record(0.1) {
      steps += 1
      height += 1
    }
    let shots = recorder.shots
    #expect((48...49).contains(steps), "0.2 seconds of slowed time in turns of a 240th")
    #expect(shots.first?.time == 0)
    #expect(zip(shots, shots.dropFirst()).allSatisfy { $1.time - $0.time >= 1.0 / 120 - 1e-9 })
    #expect((shots.last?.time ?? 1) <= 0.1)
    #expect((10...12).contains(shots.count))
    #expect(shots.first?.frame.height == 101)
    #expect(shots.first?.image.width == Int(20 * Backdrop.scale))

    let frames = recorder.frames()
    #expect(frames.count == Int(((shots.last?.time ?? 0) * 60).rounded(.down)) + 1)
    #expect(frames.first?.time == 0)
    for (index, frame) in frames.enumerated() {
      #expect(frame.time <= Double(index) / 60 + 1e-9)
    }
    #expect(LiveFrameRecorder(view: view, frame: { .zero }).frames().isEmpty)
  }

  @Test func aResizeEasesInAndOutAndKeepsTheTopEdge() {
    let from = CGRect(x: 10, y: 500, width: 300, height: 200)
    let to = CGRect(x: 10, y: 300, width: 300, height: 400)
    #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: 0).height == 200)
    #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: 1) == to)
    #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: 0.5).height == 300)
    #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: 0.25).height == 225)
    #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: 2) == to)
    for progress in stride(from: 0.0, through: 1, by: 0.1) {
      #expect(LiveFrameRecorder.resizing(from: from, to: to, progress: progress).maxY == 700)
    }
  }

  /// Each drawing on its canvas: the window at the top edge inside the pad, the backdrop round it.
  @Test func eachDrawingIsLaidOnOneCanvas() throws {
    let view = OffscreenRenderer.host(
      Color(red: 0, green: 0, blue: 1).frame(width: 40, height: 20), appearance: .light)
    let small = LiveFrameRecorder.Shot(
      time: 0, image: try OffscreenRenderer.image(of: view),
      frame: CGRect(x: 0, y: 0, width: 40, height: 20))
    let large = LiveFrameRecorder.Shot(
      time: 0.1, image: small.image, frame: CGRect(x: 0, y: 0, width: 40, height: 60))
    let laid = try LiveFrameRecorder.canvas(
      [small, large], pad: 10, corner: 4,
      background: CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1),
      card: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), shadow: nil)
    #expect(laid.count == 2)
    let canvas = laid[0]
    #expect(canvas.pixelsWide == Int(60 * Backdrop.scale))
    #expect(canvas.pixelsHigh == Int(80 * Backdrop.scale))
    let scale = Int(Backdrop.scale)
    #expect(canvas.pixel(x: 2 * scale, y: 2 * scale) == [128, 128, 128, 255])
    #expect(canvas.pixel(x: 30 * scale, y: 20 * scale)?.prefix(3) == [0, 0, 255])
    #expect(canvas.pixel(x: 30 * scale, y: 50 * scale) == [128, 128, 128, 255], "below the window")
  }

  @Test func theIndexListsEachImageAndARunCanDrawAFew() throws {
    let frame = try OffscreenRenderer.render(
      Color.red, size: CGSize(width: 4, height: 2), appearance: .dark)
    var index = SnapshotIndex(note: "Drawn offscreen.")
    index.add(frame, file: "menu-dark.png", labels: ["appearance": "dark", "file": "ignored"])
    #expect(index.images.count == 1)
    #expect(index.images[0]["file"] == "menu-dark.png")
    #expect(index.images[0]["pixelsWide"] == String(frame.pixelsWide))
    let object = try #require(
      try JSONSerialization.jsonObject(with: index.json()) as? [String: Any])
    #expect(object["note"] as? String == "Drawn offscreen.")
    #expect(try index.json() == index.json())
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-index-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try index.write(to: folder)
    #expect(try Data(contentsOf: folder.appendingPathComponent("index.json")) == index.json())

    #expect(SnapshotIndex.folder(["IMAGES": "/tmp/images"], key: "IMAGES")?.path == "/tmp/images")
    #expect(SnapshotIndex.folder(["IMAGES": ""], key: "IMAGES") == nil)
    #expect(SnapshotIndex.folder([:], key: "IMAGES") == nil)
    #expect(SnapshotIndex.draws("menu-dark", only: nil))
    #expect(SnapshotIndex.draws("menu-dark", only: ""))
    #expect(SnapshotIndex.draws("menu-dark", only: "window, menu"))
    #expect(!SnapshotIndex.draws("menu-dark", only: "window,setup"))
  }
}
