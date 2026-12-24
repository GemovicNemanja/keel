import AppKit

/// Text put on a pasteboard as a person copies it.
public enum Pasteboard {
  /// Replaces what `pasteboard`, the general one by default, holds with `text` as plain text,
  /// exactly as given: nothing is added or removed. Returns whether the pasteboard took it. Throws
  /// nothing.
  @MainActor @discardableResult
  public static func copy(_ text: String, to pasteboard: NSPasteboard = .general) -> Bool {
    pasteboard.clearContents()
    return pasteboard.setString(text, forType: .string)
  }
}
