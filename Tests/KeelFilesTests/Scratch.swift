import Foundation
import Testing

@testable import KeelFiles

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

/// A unique folder under the temporary directory with a root folder inside it, removed when the
/// test is done with it. Every file a test writes lives here.
final class Scratch {
  let base: URL
  let root: URL

  init() throws {
    base = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-files-\(UUID().uuidString)", isDirectory: true)
    root = base.appendingPathComponent("root", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  deinit {
    // A test that made a folder read-only gives it back, so the folder can be removed.
    if let paths = FileManager.default.enumerator(atPath: base.path) {
      for case let path as String in paths {
        _ = chmod(base.appendingPathComponent(path).path, 0o700)
      }
    }
    try? FileManager.default.removeItem(at: base)
  }

  /// A location below the base folder, such as `root/a.md` or `outside`.
  func url(_ relative: String) -> URL { base.appendingPathComponent(relative) }

  /// Writes `text` at a path below the base folder, creating the folders above it.
  func write(_ relative: String, _ text: String) throws {
    let file = url(relative)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: file)
  }

  /// The text of a file below the base folder, or nil when nothing is there.
  func text(_ relative: String) -> String? {
    guard let data = FileManager.default.contents(atPath: url(relative).path) else { return nil }
    return String(decoding: data, as: UTF8.self)
  }

  /// The names in a folder below the base folder, sorted.
  func names(_ relative: String) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: url(relative).path).sorted()
  }

  /// Makes a symbolic link at `relative` pointing at `destination`, both below the base folder.
  func link(_ relative: String, to destination: String) throws {
    try FileManager.default.createSymbolicLink(
      atPath: url(relative).path, withDestinationPath: url(destination).path)
  }

  /// A target below the root.
  func target(_ path: String) throws(FileError) -> FileTarget {
    try FileTarget(root: root, path: path)
  }
}

/// The suffix every test writer uses.
let suffix = ".test-write"

/// A writer with the tests' suffix.
func writer() throws(FileError) -> AtomicWriter {
  try AtomicWriter(temporarySuffix: suffix)
}

/// The `FileError` that `body` throws, or nil when it throws nothing.
func caught<T>(_ body: () throws(FileError) -> T) -> FileError? {
  do throws(FileError) {
    _ = try body()
    return nil
  } catch {
    return error
  }
}

/// The bytes of a string, for expectations and contents.
func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

/// Whether this process can write where permission bits say it may not: the superuser can, so
/// tests about a read-only folder do not apply to it.
let permissionBitsApply = geteuid() != 0
