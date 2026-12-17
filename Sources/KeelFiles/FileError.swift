/// Why a file operation did not happen, or where a test stopped it. A write that throws left its
/// target as it was, except when it throws `stopped(at:)`, which leaves what a killed process
/// would, or fails after putting its file in place: `outsideRoot` when the file at the target is
/// not the one it wrote, or `system` when that check or the folder flush failed, which may leave
/// the new bytes at the target.
public enum FileError: Error, Sendable, Equatable {
  /// The target's path is not relative segments joined by `/`, each neither empty, `.` nor `..`
  /// and without a NUL byte, or its file name has the shape of a temporary file's.
  case invalidPath(String)
  /// The temporary suffix is not a dot followed by lowercase ASCII letters, digits and hyphens.
  case invalidSuffix(String)
  /// The root folder is missing, is not a folder, or cannot be examined.
  case rootUnavailable
  /// The path leaves its root: a symbolic link is on the way, at the target or at the root, or a
  /// folder on the way is no longer the one the write walked.
  case outsideRoot
  /// Something on the way to the target is not a folder.
  case notADirectory
  /// Something other than a regular file is at the target.
  case notAFile
  /// A creation found something at the target: a regular file's bytes, or nil for anything else.
  case exists(current: [UInt8]?)
  /// The target does not hold the expected bytes: its bytes, or nil when no regular file is there.
  case conflict(current: [UInt8]?)
  /// A system call failed with this `errno`, such as `ENOSPC` or `EACCES`.
  case system(code: Int32)
  /// The crash hook asked the write to stop at this point; nothing after it ran.
  case stopped(at: CrashPoint)
}
