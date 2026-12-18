import Foundation
import KeelDesignConfig
import KeelSnapshots
import Observation
import SwiftUI
import Testing

@testable import KeelDesign

/// Everything that registers a design or draws with the one in force, one test at a time, so no
/// registration leaks into another test's drawing. Each test leaves Keel's default in force.
@MainActor @Suite(.serialized) struct DesignInForce {
  @MainActor @Suite struct Registration {
    let light = DesignResolver.resolve(nil).design.tokens(.light).color.canvas
    let dark = DesignResolver.resolve(nil).design.tokens(.dark).color.canvas

    @Test func registeringAnOverrideChangesTheNextRender() throws {
      defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
      let probe = CanvasProbe().keelDesign()
      #expect(near(middle(probe, .light), bytes(light)))
      #expect(near(middle(probe, .dark), bytes(dark)))

      let diagnostics = KeelDesign.register(
        configuration: try configuration(##""color": {"canvas": {"light": "#ff0000"}}"##))
      #expect(diagnostics.isEmpty)
      #expect(near(middle(probe, .light), [255, 0, 0, 255]))
      #expect(near(middle(probe, .dark), bytes(dark)), "the dark member is the default's")

      KeelDesign.register(configuration: nil as DesignConfiguration?)
      #expect(near(middle(probe, .light), bytes(light)))
      #expect(KeelDesign.resolved == DesignResolver.resolve(nil).design)
    }

    @Test func aViewOutsideTheModifierReadsTheDefaultInLight() throws {
      defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
      KeelDesign.register(configuration: try configuration(##""color": {"canvas": "#00ff00"}"##))
      #expect(near(middle(CanvasProbe(), .dark), bytes(light)))
      #expect(near(middle(CanvasProbe().keelDesign(), .dark), [0, 255, 0, 255]))
    }

    @Test func aDesignWithOneAppearanceIsAlwaysDrawnInIt() throws {
      defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
      let diagnostics = KeelDesign.register(
        configuration: try configuration(##""appearances": ["dark"]"##))
      #expect(diagnostics.isEmpty)
      #expect(KeelDesign.resolved.appearances == [.dark])
      #expect(near(middle(CanvasProbe().keelDesign(), .light), bytes(dark)))
    }

    @Test func aValueThatFailsIsReportedAndTheRestApplies() throws {
      defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
      let diagnostics = KeelDesign.register(
        configuration: try configuration(##""color": {"canvas": "#0000ff", "edge": 4}"##))
      #expect(diagnostics.map(\.code) == ["type_mismatch"])
      #expect(near(middle(CanvasProbe().keelDesign(), .light), [0, 0, 255, 255]))
    }

    @Test func aFileIsReadAndARefusedFileLeavesTheDefaultAlone() throws {
      defer { KeelDesign.register(configuration: nil as URL?) }
      let scratch = try Scratch()
      let good = try scratch.write(
        ##"{"formatVersion": 1, "color": {"canvas": "#123456"}}"##, to: "design.json")
      #expect(KeelDesign.register(configuration: good).isEmpty)
      #expect(KeelDesign.resolved.tokens(.dark).color.canvas.hex == "#123456ff")

      let broken = try scratch.write(##"{"formatVersion": 1, "color": "#"##, to: "broken.json")
      #expect(KeelDesign.register(configuration: broken).map(\.code) == ["json_invalid"])
      #expect(KeelDesign.resolved == DesignResolver.resolve(nil).design)

      let missing = scratch.url.appendingPathComponent("missing.json")
      #expect(KeelDesign.register(configuration: missing).map(\.code) == ["file_unreadable"])
      #expect(KeelDesign.resolved == DesignResolver.resolve(nil).design)
    }

    @Test func aReloadThatIsRefusedKeepsTheLastGoodResolution() throws {
      defer { KeelDesign.register(configuration: nil as URL?) }
      let scratch = try Scratch()
      let file = try scratch.write(
        ##"{"formatVersion": 1, "color": {"canvas": "#111111"}}"##, to: "design.json")
      KeelDesign.register(configuration: file)

      try scratch.write(##"{"formatVersion": 1, "color": {"canv"##, to: "design.json")
      #expect(DesignStore.shared.reload().map(\.code) == ["json_invalid"])
      #expect(KeelDesign.resolved.tokens(.light).color.canvas.hex == "#111111ff")

      try scratch.write(##"{"formatVersion": 2}"##, to: "design.json")
      #expect(DesignStore.shared.reload().map(\.code) == ["format_version_unsupported"])
      #expect(KeelDesign.resolved.tokens(.light).color.canvas.hex == "#111111ff")

      try scratch.write(
        ##"{"formatVersion": 1, "color": {"canvas": "#222222"}}"##, to: "design.json")
      #expect(DesignStore.shared.reload().isEmpty)
      #expect(KeelDesign.resolved.tokens(.light).color.canvas.hex == "#222222ff")
    }

    @Test func registeringAConfigurationOrNothingForgetsTheFile() throws {
      defer { KeelDesign.register(configuration: nil as URL?) }
      let scratch = try Scratch()
      let file = try scratch.write(
        ##"{"formatVersion": 1, "color": {"canvas": "#333333"}}"##, to: "design.json")
      KeelDesign.register(configuration: file)
      #expect(DesignStore.shared.url == file)
      KeelDesign.register(configuration: nil as DesignConfiguration?)
      #expect(DesignStore.shared.url == nil)
      #expect(DesignStore.shared.watcher == nil)
      #expect(DesignStore.shared.reload().isEmpty)
      #expect(KeelDesign.resolved == DesignResolver.resolve(nil).design)
    }
  }

  @MainActor @Suite struct LiveReload {
    @Test func aDebugBuildWatchesTheFileAndAReleaseBuildDoesNot() throws {
      defer { KeelDesign.register(configuration: nil as URL?) }
      let scratch = try Scratch()
      let file = try scratch.write(##"{"formatVersion": 1}"##, to: "design.json")
      KeelDesign.register(configuration: file)
      #if DEBUG
        #expect(DesignStore.shared.watcher != nil)
      #else
        #expect(DesignStore.shared.watcher == nil)
      #endif
      KeelDesign.register(configuration: nil as URL?)
      #expect(DesignStore.shared.watcher == nil)
    }

    #if DEBUG
      @Test(.timeLimit(.minutes(1)))
      func aSavedChangeRedrawsWithTheNewValues() async throws {
        let store = DesignStore.shared
        let coalescing = store.coalescing
        store.coalescing = .zero
        defer {
          KeelDesign.register(configuration: nil as URL?)
          store.coalescing = coalescing
        }
        let scratch = try Scratch()
        let file = try scratch.write(
          ##"{"formatVersion": 1, "color": {"canvas": "#444444"}}"##, to: "design.json")
        KeelDesign.register(configuration: file)
        let probe = CanvasProbe().keelDesign()
        #expect(near(middle(probe, .light), [0x44, 0x44, 0x44, 255]))

        // An editor's save: the new file renamed over the old one, which the folder sees.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          withObservationTracking {
            _ = store.resolved
          } onChange: {
            done.resume()
          }
          _ = try? scratch.write(
            ##"{"formatVersion": 1, "color": {"canvas": "#555555"}}"##, to: "design.json")
        }
        #expect(store.resolved.tokens(.light).color.canvas.hex == "#555555ff")
        #expect(near(middle(probe, .light), [0x55, 0x55, 0x55, 255]))

        // A second save to the file renamed in: the watch follows the new file.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          withObservationTracking {
            _ = store.resolved
          } onChange: {
            done.resume()
          }
          _ = try? scratch.write(
            ##"{"formatVersion": 1, "color": {"canvas": "#666666"}}"##, to: "design.json")
        }
        #expect(store.resolved.tokens(.light).color.canvas.hex == "#666666ff")
      }

      @Test(.timeLimit(.minutes(1)))
      func aChangeWrittenInPlaceRedraws() async throws {
        let store = DesignStore.shared
        let coalescing = store.coalescing
        store.coalescing = .zero
        defer {
          KeelDesign.register(configuration: nil as URL?)
          store.coalescing = coalescing
        }
        let scratch = try Scratch()
        let file = try scratch.write(
          ##"{"formatVersion": 1, "color": {"canvas": "#777777"}}"##, to: "design.json")
        KeelDesign.register(configuration: file)
        #expect(store.resolved.tokens(.light).color.canvas.hex == "#777777ff")

        // An editor that writes into the file itself, which leaves its folder unchanged.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          withObservationTracking {
            _ = store.resolved
          } onChange: {
            done.resume()
          }
          _ = try? scratch.writeInPlace(
            ##"{"formatVersion": 1, "color": {"canvas": "#888888"}}"##, to: "design.json")
        }
        #expect(store.resolved.tokens(.light).color.canvas.hex == "#888888ff")
      }
    #endif
  }
}

@Suite struct AppearanceChoice {
  @Test func theSchemeAndIncreaseContrastPickTheAppearance() {
    #expect(Appearance.drawn(dark: false, increasedContrast: false) == .light)
    #expect(Appearance.drawn(dark: true, increasedContrast: false) == .dark)
    #expect(Appearance.drawn(dark: false, increasedContrast: true) == .lightContrast)
    #expect(Appearance.drawn(dark: true, increasedContrast: true) == .darkContrast)
  }

  @Test func onlyADesignWithOneAppearanceFixesTheScheme() {
    #expect(Appearance.fixedScheme([.light, .dark]) == nil)
    #expect(Appearance.fixedScheme([.dark]) == .dark)
    #expect(Appearance.fixedScheme([.light]) == .light)
    #expect(Appearance.fixedScheme([]) == nil)
  }

  @Test func colorsKeepTheirUnroundedOpacity() {
    let tint = DesignResolver.resolve(nil).design.tokens(.dark).glass.menuPanel.fill
    let resolved = Color(tint).resolve(in: EnvironmentValues())
    #expect(abs(Double(resolved.opacity) - tint.alpha) < 1e-6)
  }
}
