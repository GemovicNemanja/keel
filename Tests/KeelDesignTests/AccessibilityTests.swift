import AppKit
import Foundation
import KeelFixtures
import SwiftUI
import Testing

@testable import KeelDesign

/// The rules of `spec/design/accessibility.md` a scan of `KeelDesign`'s sources can hold.
@MainActor @Suite struct AccessibilitySources {
  /// Every Swift source of `KeelDesign`, by file name.
  func sources() throws -> [(name: String, text: String)] {
    let root = try SpecFolder.keel().url.deletingLastPathComponent()
    let folder = root.appendingPathComponent("Sources/KeelDesign")
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
      .filter { $0.hasSuffix(".swift") }.sorted()
    #expect(!names.isEmpty, "the scan finds the sources")
    return try names.map {
      ($0, try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8))
    }
  }

  /// A plain button with a label of its own (`Button {`, `Button(action:`) answers only where its
  /// label draws; one with a title (`Button("Cancel")`) is its text. A menu drawn plain gives its
  /// label a whole hit shape instead. The style's own source draws with the plain style.
  @Test func everyPlainButtonWithALabelOfItsOwnTakesTheWholeLabelStyle() throws {
    var scanned = 0
    for (name, text) in try sources() {
      var opener: String?
      var shaped = false
      for line in text.components(separatedBy: .newlines) {
        if line.contains("Button {") || line.contains("Button(") || line.contains("Menu {") {
          opener = line.trimmingCharacters(in: .whitespaces)
          shaped = false
        }
        if line.contains(".contentShape(") { shaped = true }
        guard line.contains(".buttonStyle(.plain)") else { continue }
        scanned += 1
        let found = try #require(opener, "\(name): a plain style with no button before it")
        if found.contains("Menu {") {
          #expect(shaped, "\(name): a menu drawn plain gives its label a whole hit shape")
          continue
        }
        // The whole-label style itself draws its configuration's button with the plain style.
        if found.hasPrefix("Button(role: configuration.role, action: configuration.trigger)") {
          continue
        }
        let titled = found.contains("Button(\"")
        #expect(titled, "\(name): `\(found)` draws a label of its own, so it takes .wholeLabel")
      }
    }
    #expect(scanned > 0, "the scan sees the whole-label style's own plain style")
  }

  @Test func noPartShowsASystemTooltip() throws {
    for (name, text) in try sources() {
      #expect(!text.contains(".help("), "\(name) shows the system's tooltip")
    }
  }

  /// The view drawn to pixels at twice its size.
  func pixels(_ view: some View) throws -> Data {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    return try #require(image.dataProvider?.data as Data?)
  }

  func row(_ style: some PrimitiveButtonStyle) -> some View {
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
    let plain = try pixels(row(.plain))
    #expect(!plain.allSatisfy { $0 == 0 }, "the row draws something")
    #expect(try pixels(row(.wholeLabel)) == plain)
  }
}
