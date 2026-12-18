import Dispatch
import Foundation

/// Watches one file and the folder it is in, and calls back once a burst of changes has been quiet
/// for a while. The folder sees an editor that saves by renaming a new file over the old one; the
/// file sees an editor that writes into it in place, which changes nothing in the folder. A debug
/// build watches a registered configuration file through it (`spec/design/README.md` section 1).
@MainActor final class FolderWatcher {
  private let file: URL
  private let folder: any DispatchSourceFileSystemObject
  private var contents: (any DispatchSourceFileSystemObject)?
  private let coalescing: Duration
  private let changed: @MainActor () -> Void
  private var pending: DispatchWorkItem?

  /// Starts watching `file` and its folder; nil when the folder cannot be opened. A file that does
  /// not exist yet is watched once the folder sees it appear.
  init?(file: URL, coalescing: Duration, changed: @escaping @MainActor () -> Void) {
    guard
      let folder = Self.source(
        file.deletingLastPathComponent(), [.write, .rename, .delete, .link, .extend, .attrib])
    else { return nil }
    self.file = file
    self.folder = folder
    self.coalescing = coalescing
    self.changed = changed
    folder.setEventHandler { [weak self] in
      MainActor.assumeIsolated {
        // A file renamed over the old one is a new file: watch it in place of the old one.
        self?.watchContents()
        self?.schedule()
      }
    }
    folder.resume()
    watchContents()
  }

  /// Stops watching. A change waiting out its burst is dropped.
  func cancel() {
    pending?.cancel()
    pending = nil
    contents?.cancel()
    contents = nil
    folder.cancel()
  }

  /// Watches the file now at the path for writes in place, dropping the watch on the one before.
  private func watchContents() {
    contents?.cancel()
    contents = Self.source(file, [.write, .extend, .delete, .rename, .attrib])
    contents?.setEventHandler { [weak self] in
      MainActor.assumeIsolated { self?.schedule() }
    }
    contents?.resume()
  }

  /// A source on the main queue for the file or folder at `url`; nil when it cannot be opened.
  private static func source(
    _ url: URL, _ events: DispatchSource.FileSystemEvent
  ) -> (any DispatchSourceFileSystemObject)? {
    let descriptor = open(url.path, O_EVTONLY)
    guard descriptor >= 0 else { return nil }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor, eventMask: events, queue: .main)
    source.setCancelHandler { close(descriptor) }
    return source
  }

  /// Restarts the quiet period, so only the last change of a burst calls back.
  private func schedule() {
    pending?.cancel()
    let item = DispatchWorkItem { [weak self] in
      MainActor.assumeIsolated {
        self?.pending = nil
        self?.changed()
      }
    }
    pending = item
    let (seconds, attoseconds) = coalescing.components
    let delay = Double(seconds) + Double(attoseconds) / 1e18
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
  }
}
