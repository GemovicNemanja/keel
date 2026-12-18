import Foundation
import KeelDesignConfig
import Observation
import SwiftUI
import os

/// The design in force for the whole app (`spec/design/README.md` sections 1 and 10.1): Keel's
/// default, or an app's configuration file resolved over it. Every view under `keelDesign()` reads
/// it, so registering a file redraws them all at once.
@MainActor public enum KeelDesign {
  /// Registers the app's configuration file and puts its resolution in force; nil puts Keel's
  /// default alone in force. A file refused whole leaves the default alone in force. In builds with
  /// the `DEBUG` condition the file's folder is watched, and each change to the file is read and
  /// resolved again; a change that is refused keeps the last good resolution. Throws nothing:
  /// every problem is a returned diagnostic, logged with `os.Logger` in the `design` category.
  @discardableResult
  public static func register(configuration url: URL?) -> [DesignDiagnostic] {
    DesignStore.shared.register(url)
  }

  /// Puts a configuration already read in force, resolved over Keel's default; nil puts the
  /// default alone in force. Stops watching any file registered before. Throws nothing: every
  /// problem with a value is a returned diagnostic.
  @discardableResult
  public static func register(configuration: DesignConfiguration?) -> [DesignDiagnostic] {
    DesignStore.shared.register(configuration)
  }

  /// The resolved design in force. It is observable: a view or an `withObservationTracking` block
  /// that reads it is told when a registration changes it.
  public static var resolved: ResolvedDesign { DesignStore.shared.resolved }
}

/// Keel's default resolved once, for every place that needs it before or without a registration.
enum DefaultDesign {
  static let resolved: ResolvedDesign = DesignResolver.resolve(nil).design
}

/// The one resolution in force and the file it came from.
@MainActor @Observable final class DesignStore {
  static let shared = DesignStore()

  /// How long a burst of changes to a watched file must be quiet before it is read again.
  @ObservationIgnored var coalescing: Duration = .milliseconds(150)

  private(set) var resolved: ResolvedDesign = DefaultDesign.resolved
  @ObservationIgnored private(set) var url: URL?
  @ObservationIgnored private(set) var watcher: FolderWatcher?

  func register(_ configuration: DesignConfiguration?) -> [DesignDiagnostic] {
    stopWatching()
    url = nil
    return report(apply(configuration))
  }

  func register(_ url: URL?) -> [DesignDiagnostic] {
    stopWatching()
    self.url = url
    guard let url else { return report(apply(nil)) }
    let diagnostics: [DesignDiagnostic]
    do {
      diagnostics = apply(try DesignConfiguration(contentsOf: url))
    } catch {
      set(DefaultDesign.resolved)
      diagnostics = [error.diagnostic]
    }
    #if DEBUG
      watch(url)
    #endif
    return report(diagnostics)
  }

  /// Reads the registered file again and puts it in force. A refused file keeps the resolution in
  /// force, the last good one, and returns its one diagnostic.
  @discardableResult
  func reload() -> [DesignDiagnostic] {
    guard let url else { return [] }
    do {
      return report(apply(try DesignConfiguration(contentsOf: url)))
    } catch {
      return report([error.diagnostic])
    }
  }

  /// Watches `url` and its folder, since one editor writes a file in place and another replaces
  /// it by renaming a new file over it.
  func watch(_ url: URL) {
    watcher = FolderWatcher(file: url, coalescing: coalescing) {
      [weak self] in self?.reload()
    }
  }

  func stopWatching() {
    watcher?.cancel()
    watcher = nil
  }

  private func apply(_ configuration: DesignConfiguration?) -> [DesignDiagnostic] {
    let (design, diagnostics) = DesignResolver.resolve(configuration)
    set(design)
    return diagnostics
  }

  private func set(_ design: ResolvedDesign) {
    if design != resolved { resolved = design }
  }

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName,
    category: "design")

  /// Logs every diagnostic in a debug build and the errors alone in a release build.
  private func report(_ diagnostics: [DesignDiagnostic]) -> [DesignDiagnostic] {
    for diagnostic in diagnostics {
      let member = diagnostic.appearance.map { " (\($0))" } ?? ""
      switch diagnostic.severity {
      case .error:
        Self.logger.error(
          "\(diagnostic.code, privacy: .public) at \(diagnostic.path, privacy: .public)\(member, privacy: .public)"
        )
      case .warning:
        #if DEBUG
          Self.logger.notice(
            "\(diagnostic.code, privacy: .public) at \(diagnostic.path, privacy: .public)\(member, privacy: .public)"
          )
        #endif
      }
    }
    return diagnostics
  }
}

extension EnvironmentValues {
  /// The tokens of the view's appearance in the design in force, set by `keelDesign()`. A view
  /// outside it reads Keel's default in light.
  public var keelTokens: DesignTokens {
    get { self[KeelTokensKey.self] }
    set { self[KeelTokensKey.self] = newValue }
  }
}

private struct KeelTokensKey: EnvironmentKey {
  static let defaultValue: DesignTokens = DefaultDesign.resolved.tokens(.light)
}

extension View {
  /// Applies the design in force to this view and everything in it; apply it once at the root of
  /// each scene. It reads the colour scheme and Increase Contrast, picks the appearance, sets
  /// `keelTokens`, and fixes the colour scheme when the design supports one appearance only.
  public func keelDesign() -> some View {
    modifier(KeelDesignModifier())
  }
}

private struct KeelDesignModifier: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.keelGlassOverrides) private var overrides

  func body(content: Content) -> some View {
    let design = DesignStore.shared.resolved
    let fixed = Appearance.fixedScheme(design.appearances)
    let drawn = Appearance.drawn(
      dark: (fixed ?? scheme) == .dark,
      increasedContrast: overrides.increaseContrast ?? (contrast == .increased))
    content
      .environment(\.keelTokens, design.tokens(drawn))
      .environment(\.colorScheme, fixed ?? scheme)
      .preferredColorScheme(fixed)
  }
}

/// How the system's settings pick one of the design's four appearances.
enum Appearance {
  /// The appearance drawn in a dark or light scheme, with or without Increase Contrast.
  static func drawn(dark: Bool, increasedContrast: Bool) -> DesignAppearance {
    switch (dark, increasedContrast) {
    case (false, false): return .light
    case (true, false): return .dark
    case (false, true): return .lightContrast
    case (true, true): return .darkContrast
    }
  }

  /// The one scheme a design that supports one appearance is always drawn in; nil for both.
  static func fixedScheme(_ appearances: [DesignAppearance]) -> ColorScheme? {
    guard appearances.count == 1, let only = appearances.first else { return nil }
    return only == .dark || only == .darkContrast ? .dark : .light
  }
}
