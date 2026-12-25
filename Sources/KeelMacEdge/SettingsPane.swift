import Foundation

/// A System Settings pane an app's controls open, by the anchor macOS names it with.
public enum SettingsPane: String, CaseIterable, Sendable {
  /// Privacy and Security, Full Disk Access.
  case fullDiskAccess
  /// Notifications.
  case notifications

  /// The pane's address, opened with `NSWorkspace.open(_:)`; nil only if Foundation refused the
  /// fixed address.
  public var url: URL? {
    switch self {
    case .fullDiskAccess:
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    case .notifications:
      URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    }
  }
}
