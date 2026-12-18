import AppKit
import Darwin
import Foundation

/// The platform's side of the move: `ditto`, `xattr` and `spctl` for the copy and its quarantine
/// attribute, Foundation for the folder, the rename, the Trash and the property list, AppKit for
/// the running apps, and a shell that waits for this process before `open` opens the moved copy.
/// Each tool is killed when it runs past its bound.
public struct ApplicationsMoveSystem: MoveSystem {
  /// How long Gatekeeper's assessment may take.
  public var assessBound: Duration
  /// How long any other tool may take.
  public var stepBound: Duration
  /// How long the moved copy waits for this process to end before it opens anyway.
  public var openWait: Duration

  /// The system with these bounds.
  public init(
    assessBound: Duration = .seconds(60), stepBound: Duration = .seconds(300),
    openWait: Duration = .seconds(30)
  ) {
    self.assessBound = assessBound
    self.stepBound = stepBound
    self.openWait = openWait
  }

  private static let quarantine = "com.apple.quarantine"

  /// Whether anything is at `path`, a symbolic link included.
  public func exists(_ path: String) -> Bool {
    var status = stat()
    return lstat(path, &status) == 0
  }

  /// The version `Contents/Info.plist` names, or nil when it can't be read.
  public func version(of bundle: String) -> BundleVersion? {
    let plist = URL(fileURLWithPath: join(bundle, "Contents/Info.plist"))
    guard let data = try? Data(contentsOf: plist),
      let values = try? PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any],
      let short = values["CFBundleShortVersionString"] as? String
    else { return nil }
    return BundleVersion(short: short, build: values["CFBundleVersion"] as? String)
  }

  /// Whether `folder` is a folder this user can write to.
  public func isWritable(_ folder: String) -> Bool {
    var isFolder: ObjCBool = false
    return FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder)
      && isFolder.boolValue && FileManager.default.isWritableFile(atPath: folder)
  }

  /// Makes `folder` with its parents.
  public func makeFolder(_ folder: String) throws(MoveStepError) {
    try step {
      try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    }
  }

  /// Whether a running app's bundle is `bundle`.
  public func isOpen(_ bundle: String) -> Bool {
    let wanted = PathNames(bundle)
    return NSWorkspace.shared.runningApplications.contains {
      $0.bundleURL.map { PathNames($0.path(percentEncoded: false)) == wanted } ?? false
    }
  }

  /// Copies with `ditto`, which keeps the signature and the extended attributes.
  public func copy(_ from: String, to: String) throws(MoveStepError) {
    try run("/usr/bin/ditto", [from, to], bound: stepBound)
  }

  /// Whether `xattr` finds the quarantine attribute on the bundle.
  public func isQuarantined(_ bundle: String) -> Bool {
    (try? run("/usr/bin/xattr", ["-p", Self.quarantine, bundle], bound: stepBound)) != nil
  }

  /// Whether `spctl --assess --type execute` accepts the bundle.
  public func gatekeeperAccepts(_ bundle: String) -> Bool {
    (try? run("/usr/sbin/spctl", ["--assess", "--type", "execute", bundle], bound: assessBound))
      != nil
  }

  /// Takes the attribute off with `xattr -d -r`.
  public func removeQuarantine(_ bundle: String) throws(MoveStepError) {
    try run("/usr/bin/xattr", ["-d", "-r", Self.quarantine, bundle], bound: stepBound)
  }

  /// Renames with `rename(2)`.
  public func rename(_ from: String, to: String) throws(MoveStepError) {
    guard Darwin.rename(from, to) == 0 else {
      throw MoveStepError(reason: String(cString: strerror(errno)))
    }
  }

  /// Moves `path` to the Trash as the Finder does.
  public func trash(_ path: String) throws(MoveStepError) {
    try step {
      try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
    }
  }

  /// Removes `path` and everything in it.
  public func remove(_ path: String) throws(MoveStepError) {
    try step { try FileManager.default.removeItem(atPath: path) }
  }

  /// Starts a shell that outlives this process: it waits for `processID` to end, at most
  /// `openWait`, then runs `open` on `app`.
  public func open(_ app: String, after processID: Int32) throws(MoveStepError) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = [
      "-c", Self.openScript(wait: openWait), "open-after", String(processID), app,
    ]
    try step { try process.run() }
  }

  /// The shell script that waits for the process `$1` to end, looking every quarter second for at
  /// most `wait`, and then opens the app `$2`.
  static func openScript(wait: Duration) -> String {
    let checks = max(1, Int((seconds(wait) * 4).rounded(.up)))
    return "i=0; while /bin/kill -0 \"$1\" 2>/dev/null && [ \"$i\" -lt \(checks) ]; do "
      + "/bin/sleep 0.25; i=$((i + 1)); done; exec /usr/bin/open \"$2\""
  }

  private static func seconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  }

  private func step(_ body: () throws -> Void) throws(MoveStepError) {
    do { try body() } catch { throw MoveStepError(reason: (error as NSError).localizedDescription) }
  }

  /// Runs `program` with `arguments`, its output discarded; throws unless it exits 0 within
  /// `bound`. A tool past its bound is asked to end, and killed when it is still running `grace`
  /// later, since a tool that ignores the request would otherwise hold the move forever.
  func run(
    _ program: String, _ arguments: [String], bound: Duration, grace: Duration = .seconds(5)
  ) throws(MoveStepError) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let ended = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in ended.signal() }
    try step { try process.run() }
    guard ended.wait(timeout: .now() + Self.seconds(bound)) == .success else {
      process.terminate()
      if ended.wait(timeout: .now() + Self.seconds(grace)) != .success {
        kill(process.processIdentifier, SIGKILL)
        ended.wait()
      }
      throw MoveStepError(reason: "\(program) ran past its bound of \(bound)")
    }
    guard process.terminationStatus == 0 else {
      throw MoveStepError(reason: "\(program) exited \(process.terminationStatus)")
    }
  }
}
