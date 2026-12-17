import Foundation
import Synchronization

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

/// An exclusive advisory lock on a lock file, held across processes with `flock`
/// (`spec/files/README.md`, The lock). Opening the lock file creates it when it is missing and never
/// follows a symbolic link; a child process never inherits it. The lock is released by `release()`,
/// when the value is deinitialized, or by the kernel when the process dies.
public final class FileLock: Sendable {
  private let descriptor: Mutex<Int32?>

  private init(descriptor: Int32) {
    self.descriptor = Mutex(descriptor)
  }

  deinit { release() }

  /// Waits until no other holder has the lock on `file`, then takes it. Throws
  /// `FileError.system` when the lock file cannot be opened or locked, such as `ENOENT` for a
  /// missing folder or `ELOOP` for a symbolic link.
  public static func acquire(at file: URL) throws(FileError) -> FileLock {
    let descriptor = try open(file)
    do throws(SystemError) {
      try Posix.call { flock(descriptor, LOCK_EX) }
    } catch {
      Posix.closeFile(descriptor)
      throw .system(code: error.code)
    }
    return FileLock(descriptor: descriptor)
  }

  /// Takes the lock on `file` when no other holder has it, and returns nil at once when one does.
  /// Throws `FileError.system` when the lock file cannot be opened or locked.
  public static func attempt(at file: URL) throws(FileError) -> FileLock? {
    let descriptor = try open(file)
    do throws(SystemError) {
      try Posix.call { flock(descriptor, LOCK_EX | LOCK_NB) }
    } catch {
      Posix.closeFile(descriptor)
      if error.code == EWOULDBLOCK { return nil }
      throw .system(code: error.code)
    }
    return FileLock(descriptor: descriptor)
  }

  /// Releases the lock. Releasing it again does nothing.
  public func release() {
    descriptor.withLock { held in
      guard let open = held else { return }
      _ = flock(open, LOCK_UN)
      Posix.closeFile(open)
      held = nil
    }
  }

  private static func open(_ file: URL) throws(FileError) -> Int32 {
    do throws(SystemError) {
      return try Posix.openFile(file.path, O_RDONLY | O_CREAT | O_NOFOLLOW, 0o600)
    } catch {
      throw .system(code: error.code)
    }
  }
}
