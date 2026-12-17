#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

/// The `errno` a failed system call set.
struct SystemError: Error, Equatable {
  let code: Int32
}

/// What is at a path, as `lstat` or `fstat` reports it.
struct Status: Equatable {
  enum Kind: Equatable {
    case file
    case directory
    case link
    case other
  }

  let kind: Kind
  let device: UInt64
  let inode: UInt64
  /// The permission bits, with the set-user-ID, set-group-ID and sticky bits.
  let permissions: mode_t

  init(_ info: stat) {
    switch info.st_mode & S_IFMT {
    case S_IFREG: kind = .file
    case S_IFDIR: kind = .directory
    case S_IFLNK: kind = .link
    default: kind = .other
    }
    device = UInt64(truncatingIfNeeded: info.st_dev)
    inode = UInt64(truncatingIfNeeded: info.st_ino)
    permissions = info.st_mode & 0o7777
  }

  /// Whether `other` is the same file or folder on the same volume.
  func isSame(as other: Status) -> Bool {
    device == other.device && inode == other.inode
  }
}

/// The package's system calls, so the rest of it reads as file steps.
enum Posix {
  /// Runs a system call, repeating it when a signal interrupted it, and throws its `errno` when it
  /// fails.
  @discardableResult
  static func call<T: BinaryInteger>(_ body: () -> T) throws(SystemError) -> T {
    while true {
      let result = body()
      if result != -1 { return result }
      if errno != EINTR { throw SystemError(code: errno) }
    }
  }

  /// What is at `path`, without following a final symbolic link.
  static func status(_ path: String) throws(SystemError) -> Status {
    var info = stat()
    try call { lstat(path, &info) }
    return Status(info)
  }

  /// What an open descriptor refers to.
  static func status(of descriptor: Int32) throws(SystemError) -> Status {
    var info = stat()
    try call { fstat(descriptor, &info) }
    return Status(info)
  }

  /// Opens `path` with `flags`, never into a child process the caller starts.
  static func openFile(_ path: String, _ flags: Int32, _ mode: mode_t = 0) throws(SystemError)
    -> Int32
  {
    try call { open(path, flags | O_CLOEXEC, mode) }
  }

  /// Closes a descriptor. A failed close has nothing left to undo, so it is not reported.
  static func closeFile(_ descriptor: Int32) {
    _ = close(descriptor)
  }

  /// Every byte left in an open file.
  static func readAll(_ descriptor: Int32) throws(SystemError) -> [UInt8] {
    var bytes: [UInt8] = []
    var chunk = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
      let count = try call {
        // SAFETY: read writes at most the buffer's count of bytes into the chunk the closure lends.
        chunk.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
      }
      if count == 0 { return bytes }
      bytes.append(contentsOf: chunk[0..<count])
    }
  }

  /// Writes every byte to an open file.
  static func writeAll(_ descriptor: Int32, _ bytes: [UInt8]) throws(SystemError) {
    var offset = 0
    while offset < bytes.count {
      offset += try call {
        // SAFETY: the pointer starts inside the buffer the closure lends and the count stays in it.
        bytes.withUnsafeBytes {
          write(descriptor, $0.baseAddress?.advanced(by: offset), $0.count - offset)
        }
      }
    }
  }

  /// Flushes a file's or folder's data to stable storage. Darwin's `fsync` can leave data in the
  /// drive's cache, so `F_FULLFSYNC` is asked first, and `fsync` serves a volume that refuses it.
  /// `full` is the first request; tests replace it.
  static func sync(_ descriptor: Int32, full: (Int32) -> Int32 = fullSync) throws(SystemError) {
    if full(descriptor) != -1 { return }
    try call { fsync(descriptor) }
  }

  /// Opens a folder and flushes its entries to stable storage.
  static func syncFolder(_ path: String) throws(SystemError) {
    let descriptor = try openFile(path, O_RDONLY | O_DIRECTORY)
    defer { closeFile(descriptor) }
    try sync(descriptor)
  }

  #if canImport(Darwin)
    static func fullSync(_ descriptor: Int32) -> Int32 { fcntl(descriptor, F_FULLFSYNC) }
  #else
    /// Linux's `fsync` already reaches stable storage, so there is nothing stronger to ask first.
    static func fullSync(_ descriptor: Int32) -> Int32 { -1 }
  #endif
}
