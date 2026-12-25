import AppKit

/// The system's folder panel, which leaves the choice of a folder to the person: the window it is
/// a sheet on and the folder it starts in.
public enum FolderPanel {
  /// Whether a window holds the panel as a sheet: one that shows, is no panel and holds no sheet
  /// already. Throws nothing.
  public static func holdsSheet(showing: Bool, isPanel: Bool, hasSheet: Bool) -> Bool {
    showing && !isPanel && !hasSheet
  }

  /// The window the panel is a sheet on: `window`, the one whose press asked for it, when it holds
  /// a sheet (`holdsSheet(showing:isPanel:hasSheet:)`); nil opens the panel as a window of its own.
  /// Throws nothing.
  @MainActor
  public static func host(_ window: NSWindow?) -> NSWindow? {
    guard let window,
      holdsSheet(
        showing: window.isVisible, isPanel: window is NSPanel, hasSheet: window.attachedSheet != nil
      )
    else { return nil }
    return window
  }

  /// Where the panel starts: the nearest folder at or above `path`, with a leading `~` read as
  /// `home`, or `home` when no folder below the root holds it or the path is relative.
  /// `isFolder` says whether a folder exists at a path, the file system's answer by default.
  /// Throws nothing.
  public static func start(
    for path: String, home: URL,
    isFolder: (String) -> Bool = { path in
      var folder: ObjCBool = false
      return FileManager.default.fileExists(atPath: path, isDirectory: &folder) && folder.boolValue
    }
  ) -> URL {
    var written = path
    if written == "~" || written.hasPrefix("~/") {
      written = home.path + written.dropFirst()
    }
    guard written.hasPrefix("/") else { return home }
    var candidate = URL(fileURLWithPath: written).standardizedFileURL
    while candidate.path != "/" {
      if isFolder(candidate.path) { return candidate }
      candidate.deleteLastPathComponent()
    }
    return home
  }

  /// Asks the person for one folder with the system's panel, starting in `start`, as a sheet on
  /// `window` when it holds one (`host(_:)`) or as a window of its own, and calls `chosen` with the
  /// folder they chose; a cancel calls nothing. Folders only, one at a time, with New Folder.
  /// Throws nothing.
  @MainActor
  public static func choose(
    startingAt start: URL, over window: NSWindow?, chosen: @escaping @MainActor (URL) -> Void
  ) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.directoryURL = start
    let answered = { (response: NSApplication.ModalResponse) in
      guard response == .OK, let url = panel.url else { return }
      MainActor.assumeIsolated { chosen(url) }
    }
    if let window = host(window) {
      panel.beginSheetModal(for: window, completionHandler: answered)
    } else {
      panel.begin(completionHandler: answered)
    }
  }
}
