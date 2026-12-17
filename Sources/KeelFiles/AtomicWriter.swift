import Foundation

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

/// Writes files so that a process killed at any moment leaves the old bytes or the new ones, never
/// a mix, and removes the temporary files killed writes leave (`spec/files/README.md`). The caller
/// serializes writes to one target, with `FileLock` across processes.
public struct AtomicWriter: Sendable {
  /// The end of every temporary file's name, which the consumer's own scans never read.
  public let temporarySuffix: String

  /// Makes a hard link and returns 0 or the `errno` it failed with; tests replace it.
  let makeLink: @Sendable (String, String) -> Int32

  /// A writer whose temporary files end in `temporarySuffix`, such as `.app-write`. Throws
  /// `FileError.invalidSuffix` unless it is a dot followed by lowercase ASCII letters, digits and
  /// hyphens.
  public init(temporarySuffix: String) throws(FileError) {
    try self.init(temporarySuffix: temporarySuffix, makeLink: hardLink)
  }

  /// A writer whose hard links go through `makeLink`.
  init(
    temporarySuffix: String, makeLink: @escaping @Sendable (String, String) -> Int32
  ) throws(FileError) {
    let tail = temporarySuffix.utf8.dropFirst()
    guard temporarySuffix.utf8.first == UInt8(ascii: "."), !tail.isEmpty,
      tail.allSatisfy({ isLowerHex($0) || (0x61...0x7A).contains($0) || $0 == UInt8(ascii: "-") })
    else { throw .invalidSuffix(temporarySuffix) }
    self.temporarySuffix = temporarySuffix
    self.makeLink = makeLink
  }

  /// The bytes of the regular file at `target`, or nil when nothing is there or a folder on the
  /// way is missing. Throws `FileError` when the path leaves its root, something on the way is not
  /// a folder, something other than a regular file is at the target, or a read fails.
  public func read(_ target: FileTarget) throws(FileError) -> [UInt8]? {
    guard try walk(target, create: false) != nil else { return nil }
    switch try found(at: target.filePath) {
    case .absent: return nil
    case .file(let bytes, _): return bytes
    case .other: throw .notAFile
    }
  }

  /// Puts `bytes` at `target` when it holds what `expectation` says, and returns once the new file
  /// and its folder are on stable storage. `crash` is asked at each `CrashPoint` the write passes;
  /// when it answers true the write stops there as a killed process would and throws
  /// `FileError.stopped(at:)`. Throws `FileError` for a target that leaves its root, a target that
  /// does not hold what was expected (`exists` or `conflict`, with what is there), or a failed
  /// system call. A failure before the file is put in place leaves the target as it was; one in
  /// the check of the file in place or the folder flush after it may leave the new bytes there.
  public func write(
    _ bytes: [UInt8], to target: FileTarget, expecting expectation: FileExpectation,
    crash: (CrashPoint) -> Bool = { _ in false }
  ) throws(FileError) {
    guard !isLeftoverName(target.name) else { throw .invalidPath(target.path) }
    let create = expectation == .absent
    guard let folders = try walk(target, create: create) else { throw .conflict(current: nil) }
    let replaced = try check(expectation, try found(at: target.filePath))
    let parent = target.folderPaths[target.folderPaths.count - 1]
    let temporary = parent + "/" + temporaryName(for: target.name)
    let written = try writeTemporary(temporary, bytes, replaced?.permissions, crash)
    let placed = Result { () throws(FileError) in
      try place(temporary, target, expectation, folders, written, crash)
    }
    if case .failure(let error) = placed {
      if case .stopped = error { throw error }
      _ = unlink(temporary)
      throw error
    }
    if crash(.afterReplace) { throw .stopped(at: .afterReplace) }
  }

  /// Whether `name` is a temporary file's name: a dot, a non-empty file name, a dot, sixteen
  /// lowercase hexadecimal digits and the suffix. Nothing else matches.
  public func isLeftoverName(_ name: String) -> Bool {
    let bytes = Array(name.utf8)
    let suffix = Array(temporarySuffix.utf8)
    guard bytes.first == UInt8(ascii: "."), bytes.count > 1 + suffix.count,
      bytes.suffix(suffix.count).elementsEqual(suffix)
    else { return false }
    let inner = bytes[1..<(bytes.count - suffix.count)]
    guard let dot = inner.lastIndex(of: UInt8(ascii: ".")) else { return false }
    let random = inner[(dot + 1)...]
    return random.count == 2 * randomBytes && random.allSatisfy(isLowerHex)
      && isFileName(inner[..<dot])
  }

  /// Removes every regular file whose name is a leftover (`isLeftoverName`) in `root` and every
  /// folder below it, never following or removing a symbolic link; a root that is not a folder is
  /// left alone. Call it at startup, before reading the folders. Returns what it removed and what
  /// it could not.
  public func sweepLeftovers(in root: URL) -> LeftoverSweep {
    var removed: [URL] = []
    var failed: [URL] = []
    var folders = [root.path]
    while let folder = folders.popLast() {
      // A folder replaced by a link since it was listed is not followed.
      guard (try? Posix.status(folder))?.kind == .directory,
        let names = try? FileManager.default.contentsOfDirectory(atPath: folder)
      else { continue }
      for name in names {
        let path = folder.hasSuffix("/") ? folder + name : folder + "/" + name
        switch (try? Posix.status(path))?.kind {
        case .directory:
          folders.append(path)
        case .file where isLeftoverName(name):
          if unlink(path) == 0 {
            removed.append(URL(fileURLWithPath: path))
          } else {
            failed.append(URL(fileURLWithPath: path))
          }
        default:
          continue
        }
      }
    }
    return LeftoverSweep(
      removed: removed.sorted { $0.path < $1.path }, failed: failed.sorted { $0.path < $1.path })
  }
}

/// What a leftover sweep did.
public struct LeftoverSweep: Sendable, Equatable {
  /// The temporary files it removed, sorted by path.
  public let removed: [URL]
  /// The temporary files it could not remove, sorted by path. They stay, and no scan reads them.
  public let failed: [URL]
}

/// How many random bytes a temporary name carries, as two hexadecimal digits each.
private let randomBytes = 8

private func isLowerHex(_ byte: UInt8) -> Bool {
  (0x30...0x39).contains(byte) || (0x61...0x66).contains(byte)
}

private func isFileName<C: Collection<UInt8>>(_ name: C) -> Bool {
  !name.isEmpty && !name.elementsEqual([0x2E]) && !name.elementsEqual([0x2E, 0x2E])
    && !name.contains(0x2F) && !name.contains(0)
}

/// What is at a target.
enum Found: Equatable {
  case absent
  case file([UInt8], permissions: mode_t)
  case other
}

/// A folder on the way to a target, with its identity when the walk passed it.
struct Folder {
  let path: String
  let status: Status
}

extension AtomicWriter {
  /// The folders from the root to the target's parent, each with its identity, creating a missing
  /// one when `create` is set and otherwise returning nil, since nothing can be at the target.
  func walk(_ target: FileTarget, create: Bool) throws(FileError) -> [Folder]? {
    let paths = target.folderPaths
    let root: Status
    do throws(SystemError) {
      root = try Posix.status(paths[0])
    } catch {
      throw .rootUnavailable
    }
    switch root.kind {
    case .link: throw .outsideRoot
    case .directory: break
    default: throw .rootUnavailable
    }
    var folders = [Folder(path: paths[0], status: root)]
    for (parent, path) in zip(paths, paths.dropFirst()) {
      var status: Status
      do throws(SystemError) {
        status = try Posix.status(path)
      } catch {
        guard error.code == ENOENT else { throw .system(code: error.code) }
        guard create else { return nil }
        if mkdir(path, 0o777) == 0 {
          try system { () throws(SystemError) in try Posix.syncFolder(parent) }
        } else if errno != EEXIST {
          throw .system(code: errno)
        }
        status = try system { () throws(SystemError) in try Posix.status(path) }
      }
      switch status.kind {
      case .link: throw .outsideRoot
      case .directory: folders.append(Folder(path: path, status: status))
      default: throw .notADirectory
      }
    }
    return folders
  }

  /// Checks that every folder on the way is still the one the walk recorded. A root that is gone
  /// is unavailable; any other change leaves the root.
  func recheck(_ folders: [Folder]) throws(FileError) {
    for (index, folder) in folders.enumerated() {
      let now: Status
      do throws(SystemError) {
        now = try Posix.status(folder.path)
      } catch {
        throw index == 0 && error.code == ENOENT ? .rootUnavailable : .outsideRoot
      }
      guard now.kind == .directory, now.isSame(as: folder.status) else { throw .outsideRoot }
    }
  }

  /// What is at `path`, read without following a symbolic link.
  func found(at path: String) throws(FileError) -> Found {
    let status: Status
    do throws(SystemError) {
      status = try Posix.status(path)
    } catch {
      guard error.code == ENOENT else { throw .system(code: error.code) }
      return .absent
    }
    switch status.kind {
    case .link: throw .outsideRoot
    case .file: break
    default: return .other
    }
    let descriptor: Int32
    do throws(SystemError) {
      descriptor = try Posix.openFile(path, O_RDONLY | O_NOFOLLOW)
    } catch {
      switch error.code {
      case ELOOP: throw .outsideRoot
      case ENOENT: return .absent
      default: throw .system(code: error.code)
      }
    }
    defer { Posix.closeFile(descriptor) }
    let bytes = try system { () throws(SystemError) in try Posix.readAll(descriptor) }
    return .file(bytes, permissions: status.permissions)
  }

  /// Holds what was found to the expectation, returning the file a write replaces.
  func check(_ expectation: FileExpectation, _ found: Found) throws(FileError) -> (
    bytes: [UInt8], permissions: mode_t
  )? {
    switch (expectation, found) {
    case (.absent, .absent): return nil
    case (.absent, .file(let bytes, _)): throw .exists(current: bytes)
    case (.absent, .other): throw .exists(current: nil)
    case (.holding(let expected), .file(let bytes, let permissions)):
      guard bytes == expected else { throw .conflict(current: bytes) }
      return (bytes, permissions)
    case (.holding, .absent), (.holding, .other): throw .conflict(current: nil)
    }
  }

  /// `.<name>.<sixteen lowercase hexadecimal digits><suffix>`, random from the system's source.
  func temporaryName(for name: String) -> String {
    var generator = SystemRandomNumberGenerator()
    let digits = Array("0123456789abcdef")
    let random = (0..<randomBytes).map { _ in
      let byte = UInt8.random(in: 0...255, using: &generator)
      return String([digits[Int(byte >> 4)], digits[Int(byte & 0x0F)]])
    }
    return "." + name + "." + random.joined() + temporarySuffix
  }

  /// Creates the temporary file, writes the bytes, gives it the permissions of the file it
  /// replaces, flushes it and returns its identity. A failure removes it.
  func writeTemporary(
    _ path: String, _ bytes: [UInt8], _ permissions: mode_t?, _ crash: (CrashPoint) -> Bool
  ) throws(FileError) -> Status {
    let descriptor = try system { () throws(SystemError) in
      try Posix.openFile(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o666)
    }
    defer { Posix.closeFile(descriptor) }
    if crash(.afterTemporaryCreated) { throw .stopped(at: .afterTemporaryCreated) }
    let written = Result { () throws(SystemError) -> Status in
      try Posix.writeAll(descriptor, bytes)
      if let permissions { try Posix.call { fchmod(descriptor, permissions) } }
      try Posix.sync(descriptor)
      return try Posix.status(of: descriptor)
    }
    switch written {
    case .failure(let error):
      _ = unlink(path)
      throw .system(code: error.code)
    case .success(let status):
      if crash(.afterTemporarySynced) { throw .stopped(at: .afterTemporarySynced) }
      return status
    }
  }

  /// Puts the temporary file at the target once the folders are still the ones walked and the
  /// target still holds what was expected, then checks that the file there is the one written.
  func place(
    _ temporary: String, _ target: FileTarget, _ expectation: FileExpectation,
    _ folders: [Folder], _ written: Status, _ crash: (CrashPoint) -> Bool
  ) throws(FileError) {
    let file = target.filePath
    try recheck(folders)
    _ = try check(expectation, try found(at: file))
    if expectation == .absent {
      switch makeLink(temporary, file) {
      case 0:
        if crash(.afterLink) { throw .stopped(at: .afterLink) }
        // The file is in place; a temporary name that stays is a leftover the sweep removes.
        _ = unlink(temporary)
      case EEXIST:
        _ = try check(expectation, try found(at: file))
        throw .exists(current: nil)
      case ENOTSUP, EOPNOTSUPP, ENOSYS, EPERM:
        // A volume without hard links gets the rename, after the absence check above; Linux
        // reports such a volume with EPERM.
        try system { () throws(SystemError) in try Posix.call { rename(temporary, file) } }
      case let code:
        throw .system(code: code)
      }
    } else {
      try system { () throws(SystemError) in try Posix.call { rename(temporary, file) } }
    }
    let landed = try system { () throws(SystemError) in try Posix.status(file) }
    guard landed.kind == .file, landed.isSame(as: written) else { throw .outsideRoot }
    try system { () throws(SystemError) in try Posix.syncFolder(folders[folders.count - 1].path) }
  }
}

/// Links `to` to the file at `from`, returning 0 or the `errno` it failed with.
private func hardLink(_ from: String, _ to: String) -> Int32 {
  link(from, to) == 0 ? 0 : errno
}

/// Runs a system step and reports its failure as `FileError.system`.
@discardableResult
private func system<T>(_ body: () throws(SystemError) -> T) throws(FileError) -> T {
  do throws(SystemError) {
    return try body()
  } catch {
    throw .system(code: error.code)
  }
}
