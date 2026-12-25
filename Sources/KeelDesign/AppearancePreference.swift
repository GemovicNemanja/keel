import AppKit
import SwiftUI

/// The appearance a person picks for an app (`spec/design/README.md` section 10.2): the Mac's
/// own, or always light, or always dark. Each raw value is the word a settings file keeps; the
/// words a person reads for them are the app's. `keelDesign()` follows whatever appearance the
/// app, the window or the view is drawn in, so setting one of these redraws every view.
public enum AppearancePreference: String, CaseIterable, Sendable {
  /// The Mac's own appearance, and every change to it.
  case system
  /// Always light.
  case light
  /// Always dark.
  case dark

  /// The colour scheme to fix a SwiftUI scene to with `preferredColorScheme(_:)`; nil follows
  /// the Mac.
  public var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }

  /// The name of the AppKit appearance; nil follows the Mac.
  public var appearanceName: NSAppearance.Name? {
    switch self {
    case .system: return nil
    case .light: return .aqua
    case .dark: return .darkAqua
    }
  }

  /// The AppKit appearance to set on the application, a window or a view (`appearance`); nil
  /// follows the Mac, and Increase Contrast still applies on top of either.
  public var appearance: NSAppearance? {
    appearanceName.flatMap { NSAppearance(named: $0) }
  }
}
