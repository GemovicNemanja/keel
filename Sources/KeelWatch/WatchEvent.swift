import CoreServices

/// One event of a file-system event stream: the folder whose entries changed, as the stream
/// reports it, and the stream's flags for it.
public struct WatchEvent: Sendable, Hashable {
  /// The folder the event concerns, as the stream spells it: FSEvents resolves symbolic links and
  /// ends a folder's path with a slash.
  public var path: String
  /// The stream's flags for the event.
  public var flags: WatchEventFlags

  /// An event at `path` with `flags`.
  public init(path: String, flags: WatchEventFlags) {
    self.path = path
    self.flags = flags
  }
}

/// The flags of an FSEvents event that decide what must be read again; every other flag is kept in
/// `rawValue` and changes nothing.
public struct WatchEventFlags: OptionSet, Sendable, Hashable {
  /// The flags as FSEvents delivers them (`FSEventStreamEventFlags`).
  public let rawValue: UInt32

  /// Flags from FSEvents' raw value.
  public init(rawValue: UInt32) { self.rawValue = rawValue }

  /// Events below the path were coalesced, so every folder below it must be read again.
  public static let mustScanSubdirectories = Self(flag: kFSEventStreamEventFlagMustScanSubDirs)
  /// This process fell behind and events were dropped.
  public static let userDropped = Self(flag: kFSEventStreamEventFlagUserDropped)
  /// The kernel fell behind and events were dropped.
  public static let kernelDropped = Self(flag: kFSEventStreamEventFlagKernelDropped)
  /// The event identifiers wrapped around.
  public static let eventIdentifiersWrapped = Self(flag: kFSEventStreamEventFlagEventIdsWrapped)
  /// A watched path itself, or a folder above it, was created, moved or removed.
  public static let rootChanged = Self(flag: kFSEventStreamEventFlagRootChanged)
  /// A volume was mounted below a watched path.
  public static let mount = Self(flag: kFSEventStreamEventFlagMount)
  /// A volume was unmounted below a watched path.
  public static let unmount = Self(flag: kFSEventStreamEventFlagUnmount)

  /// The flags that say events were lost or coalesced, so what changed is unknown.
  public static let lost: Self = [
    .mustScanSubdirectories, .userDropped, .kernelDropped, .eventIdentifiersWrapped,
  ]
  /// The flags that say a watched path itself, or a volume below one, appeared, moved or went
  /// away.
  public static let watchedPathChanged: Self = [.rootChanged, .mount, .unmount]

  private init(flag: Int) { rawValue = UInt32(truncatingIfNeeded: flag) }
}

/// What a change calls for: the flag table of FSEvents, read once.
public enum WatchChange: Sendable, Hashable {
  /// The entries of this folder, or this file, changed.
  case at(String)
  /// Events were lost or coalesced: everything is read again.
  case lost
  /// A watched path, or a volume below one, appeared, moved or went away: the paths are watched
  /// again and everything is read again.
  case moved

  /// The change an event calls for. A moved path outranks lost events, which outrank a change at
  /// the event's path.
  public init(_ event: WatchEvent) {
    if !event.flags.isDisjoint(with: .watchedPathChanged) {
      self = .moved
    } else if !event.flags.isDisjoint(with: .lost) {
      self = .lost
    } else {
      self = .at(event.path)
    }
  }
}
