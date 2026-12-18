import Darwin

/// What a periodic check compares to find a change no event reported, read with `lstat` and
/// without opening the file: its identity, its size and its two change times. A file replaced by a
/// rename has a new identity; one written in place has a new size or new times.
public struct FileStamp: Sendable, Hashable {
  /// The device the file is on.
  public var device: Int64
  /// The file's inode on that device.
  public var inode: UInt64
  /// The size in bytes.
  public var size: Int64
  /// When the contents last changed, in nanoseconds since 1970.
  public var modified: Int64
  /// When the contents or the metadata last changed, in nanoseconds since 1970.
  public var changed: Int64

  /// A stamp of these values, such as one a consumer stored.
  public init(device: Int64, inode: UInt64, size: Int64, modified: Int64, changed: Int64) {
    self.device = device
    self.inode = inode
    self.size = size
    self.modified = modified
    self.changed = changed
  }

  /// The stamp of the file at `path`, without following a symbolic link there; nil when nothing
  /// can be read there, which a check counts as a change.
  public init?(path: String) {
    var status = stat()
    guard lstat(path, &status) == 0 else { return nil }
    self.init(
      device: Int64(status.st_dev), inode: UInt64(status.st_ino), size: Int64(status.st_size),
      modified: Self.nanoseconds(status.st_mtimespec),
      changed: Self.nanoseconds(status.st_ctimespec))
  }

  private static func nanoseconds(_ time: timespec) -> Int64 {
    Int64(time.tv_sec) &* 1_000_000_000 &+ Int64(time.tv_nsec)
  }
}
