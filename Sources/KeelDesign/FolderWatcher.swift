import Dispatch
import Foundation

/// Watches one folder and calls back once a burst of changes in it has been quiet for a while, so
/// an editor's save (a temporary file written, then renamed over the original) reads once. A
/// debug build watches a registered configuration file through it (`spec/design/README.md`
/// section 1).
@MainActor final class FolderWatcher {
  private let source: any DispatchSourceFileSystemObject
  private let coalescing: Duration
  private let changed: @MainActor () -> Void
  private var pending: DispatchWorkItem?

  /// Starts watching `folder`; nil when it cannot be opened.
  init?(folder: URL, coalescing: Duration, changed: @escaping @MainActor () -> Void) {
    let descriptor = open(folder.path, O_EVTONLY)
    guard descriptor >= 0 else { return nil }
    self.coalescing = coalescing
    self.changed = changed
    source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor, eventMask: [.write, .rename, .delete, .link, .extend, .attrib],
      queue: .main)
    source.setEventHandler { [weak self] in
      MainActor.assumeIsolated { self?.schedule() }
    }
    source.setCancelHandler { close(descriptor) }
    source.resume()
  }

  /// Stops watching. A change waiting out its burst is dropped.
  func cancel() {
    pending?.cancel()
    pending = nil
    source.cancel()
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
