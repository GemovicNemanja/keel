import CoreServices
import Dispatch
import Foundation
import Synchronization

/// Starts event streams over folders. A watcher takes `FSEventSource` unless it is given another;
/// a test substitutes a stand-in whose events it sends by hand.
public protocol WatchEventSource: Sendable {
  /// Starts watching every folder in `paths` and everything below them, from now on, and calls
  /// `deliver` with each batch of events, one batch at a time. `latency` is how long the stream
  /// gathers events after the first of a burst, which it delivers at once. Throws `WatchError`
  /// when the stream cannot start.
  func start(
    paths: [String], latency: Duration, deliver: @escaping @Sendable ([WatchEvent]) -> Void
  ) throws(WatchError) -> any WatchStream
}

/// A running event stream.
public protocol WatchStream: Sendable {
  /// Stops the stream; it delivers nothing afterwards. Stopping it again does nothing.
  func stop()
}

/// Why an event stream could not start.
public enum WatchError: Error, Sendable, Hashable {
  /// `FSEventStreamCreate` returned no stream.
  case notCreated
  /// `FSEventStreamStart` refused.
  case notStarted
}

/// Event streams from FSEvents, created directly: each stream reports the folders whose entries
/// changed, never single files, and says when it lost or coalesced events, when a watched path
/// itself moved or went away, and when a volume was mounted or unmounted below one. It needs no
/// permission and shows no dialog.
public struct FSEventSource: WatchEventSource {
  /// The FSEvents source.
  public init() {}

  /// Starts an FSEvents stream over `paths` on a serial queue of its own, from now on, with the
  /// first event of a burst delivered at once and changes to the watched paths themselves
  /// reported. Throws `WatchError.notCreated` or `.notStarted` when FSEvents refuses.
  public func start(
    paths: [String], latency: Duration, deliver: @escaping @Sendable ([WatchEvent]) -> Void
  ) throws(WatchError) -> any WatchStream {
    try FSEventStream(paths: paths, latency: latency, delivery: Delivery(deliver))
  }
}

/// What a stream's callback reaches: the handler, until the stream stops.
private final class Delivery: Sendable {
  private let deliver: @Sendable ([WatchEvent]) -> Void
  let stopped = Atomic(false)

  init(_ deliver: @escaping @Sendable ([WatchEvent]) -> Void) { self.deliver = deliver }

  func send(_ events: [WatchEvent]) {
    if !stopped.load(ordering: .acquiring) { deliver(events) }
  }
}

/// The stream reference, carried to the stream's own queue for the teardown.
// SAFETY: after `FSEventStream.init` schedules and starts the stream, the reference is used only
// by the teardown, once, on the stream's serial queue; the delivery's stopped flag makes it once.
private struct StreamReference: @unchecked Sendable {
  let value: FSEventStreamRef
}

private final class FSEventStream: WatchStream {
  private let stream: StreamReference
  private let queue: DispatchQueue
  private let delivery: Delivery
  private let ownQueue = DispatchSpecificKey<Bool>()

  init(paths: [String], latency: Duration, delivery: Delivery) throws(WatchError) {
    self.delivery = delivery
    queue = DispatchQueue(label: "keel.watch.fsevents")
    queue.setSpecific(key: ownQueue, value: true)
    // SAFETY: the context holds `delivery` unretained; this stream holds it, and the teardown keeps
    // it until `FSEventStreamRelease`, after which FSEvents calls nothing.
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(delivery).toOpaque(), retain: nil, release: nil,
      copyDescription: nil)
    let (seconds, attoseconds) = latency.components
    let created = FSEventStreamCreate(
      nil, fsEventsCallback, &context, paths as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
      Double(seconds) + Double(attoseconds) / 1e18,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot))
    guard let created else { throw .notCreated }
    stream = StreamReference(value: created)
    FSEventStreamSetDispatchQueue(created, queue)
    guard FSEventStreamStart(created) else {
      // FSEventStreamStop may be called only on a started stream, so this one is only invalidated
      // and released; the stopped flag keeps `deinit` from tearing it down again.
      delivery.stopped.store(true, ordering: .releasing)
      FSEventStreamInvalidate(created)
      FSEventStreamRelease(created)
      throw .notStarted
    }
  }

  deinit { stop() }

  /// Stops the stream on its own queue. From another thread it returns once a batch in delivery
  /// has finished; from the stream's own queue, as when the handler drops the last holder of the
  /// stream, the teardown follows the batch, and nothing is delivered in between.
  func stop() {
    guard !delivery.stopped.exchange(true, ordering: .acquiringAndReleasing) else { return }
    let stream = stream
    let teardown: @Sendable () -> Void = { [delivery] in
      FSEventStreamStop(stream.value)
      FSEventStreamInvalidate(stream.value)
      FSEventStreamRelease(stream.value)
      withExtendedLifetime(delivery) {}
    }
    if DispatchQueue.getSpecific(key: ownQueue) == true {
      queue.async(execute: teardown)
    } else {
      queue.sync(execute: teardown)
    }
  }
}

/// What FSEvents calls on the stream's queue: the batch, decoded, handed to the delivery. Without
/// `kFSEventStreamCreateFlagUseCFTypes`, the paths are a C array of C strings.
private let fsEventsCallback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
  guard let info else { return }
  // SAFETY: `info` is the `Delivery` the stream was created with, which the stream holds until its
  // teardown, after which FSEvents calls nothing.
  let delivery = Unmanaged<Delivery>.fromOpaque(info).takeUnretainedValue()
  // SAFETY: FSEvents passes `count` NUL-terminated paths and `count` flags, valid for this call.
  let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
  var events: [WatchEvent] = []
  events.reserveCapacity(count)
  for index in 0..<count {
    events.append(
      WatchEvent(
        path: String(cString: names[index]), flags: WatchEventFlags(rawValue: flags[index]))
    )
  }
  delivery.send(events)
}
