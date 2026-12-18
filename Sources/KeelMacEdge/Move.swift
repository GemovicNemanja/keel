import Foundation

/// A bundle's version: `CFBundleShortVersionString`'s numbers, then `CFBundleVersion`, compared
/// in that order.
public struct BundleVersion: Hashable, Comparable, Sendable {
  /// The short version's numbers, such as `[1, 2, 0]` for `1.2.0`.
  public var release: [UInt64]
  /// The build number; 0 when the bundle names none, or one that is not a number.
  public var build: UInt64

  /// The version of `release` and `build`.
  public init(release: [UInt64], build: UInt64) {
    self.release = release
    self.build = build
  }

  /// The version a property list names, or nil when its short version is not dotted numbers.
  public init?(short: String, build: String?) {
    var release: [UInt64] = []
    for part in short.trimmingCharacters(in: .whitespaces).split(
      separator: ".", omittingEmptySubsequences: false)
    {
      guard let number = UInt64(part) else { return nil }
      release.append(number)
    }
    self.init(
      release: release,
      build: build.flatMap { UInt64($0.trimmingCharacters(in: .whitespaces)) } ?? 0)
  }

  /// Whether `left` comes before `right`: by release, number by number, then by build.
  public static func < (left: BundleVersion, right: BundleVersion) -> Bool {
    if left.release != right.release {
      return left.release.lexicographicallyPrecedes(right.release)
    }
    return left.build < right.build
  }
}

/// What the move asks of the platform: `ApplicationsMoveSystem`, or a stand-in in tests, so no
/// test copies, trashes or opens a real app. Paths are absolute.
public protocol MoveSystem: Sendable {
  /// Whether anything is at `path`, a symbolic link included.
  func exists(_ path: String) -> Bool
  /// The version of the bundle at `bundle`, or nil when its property list can't be read.
  func version(of bundle: String) -> BundleVersion?
  /// Whether this user can make a bundle in the folder `folder`.
  func isWritable(_ folder: String) -> Bool
  /// Makes the folder `folder` with its parents.
  func makeFolder(_ folder: String) throws(MoveStepError)
  /// Whether an app runs from the bundle at `bundle`.
  func isOpen(_ bundle: String) -> Bool
  /// Copies the bundle `from` to `to`, keeping its signature and extended attributes.
  func copy(_ from: String, to: String) throws(MoveStepError)
  /// Whether the bundle carries the download quarantine attribute.
  func isQuarantined(_ bundle: String) -> Bool
  /// Whether Gatekeeper accepts the bundle to run.
  func gatekeeperAccepts(_ bundle: String) -> Bool
  /// Takes the download quarantine attribute off everything in the bundle.
  func removeQuarantine(_ bundle: String) throws(MoveStepError)
  /// Renames `from` to `to`.
  func rename(_ from: String, to: String) throws(MoveStepError)
  /// Moves `path` to the login user's Trash.
  func trash(_ path: String) throws(MoveStepError)
  /// Removes `path` and everything in it.
  func remove(_ path: String) throws(MoveStepError)
  /// Opens the app at `app` once the process `processID` has ended.
  func open(_ app: String, after processID: Int32) throws(MoveStepError)
}

/// Why one step of a move failed, as the platform said it.
public struct MoveStepError: Error, Hashable, Sendable {
  /// The platform's reason, for the app's log; never a sentence for the person.
  public var reason: String

  /// The error of `reason`.
  public init(reason: String) { self.reason = reason }
}

/// What a move is of.
public struct MoveRequest: Hashable, Sendable {
  /// The folder the person opened the copy from (`BundleOrigin.path`), never the random one
  /// App Translocation runs it from.
  public var bundle: String
  /// Where the app is installed, with the bundle's name and the login home.
  public var locations: InstalledLocations
  /// This process's ID, which the moved copy waits on before it opens.
  public var processID: Int32

  /// A move of `bundle` to `locations`, for the process `processID`.
  public init(bundle: String, locations: InstalledLocations, processID: Int32) {
    self.bundle = bundle
    self.locations = locations
    self.processID = processID
  }
}

/// Why a move did not finish; this copy stays where it is and keeps running.
public enum MoveFailure: Hashable, Sendable {
  /// Neither Applications folder can take the bundle.
  case noFolder
  /// The installed copy is open, and is never replaced while it runs.
  case installedOpen
  /// The copy could not be made or put in place.
  case copyFailed
  /// The installed copy could not be set aside to be replaced; it stays.
  case replaceFailed
  /// The copy in Applications could not be opened. It may already be in place, the copy it
  /// replaced in the Trash.
  case openFailed
}

/// How a move ended.
public enum MoveOutcome: Hashable, Sendable {
  /// The copy in Applications at `app` opens once this process ends: the app quits now.
  case moved(app: String)
  /// A newer copy at `app` was already installed; it opens instead, and the app quits now.
  case newerInstalled(app: String)
  /// The move did not finish; the app asks again with why.
  case failed(MoveFailure)
}

/// Something a move did that the app may log: a step that failed without stopping the move, the
/// quarantine attribute kept, or a newer copy opened instead.
public enum MoveNote: Hashable, Sendable {
  /// The step on `path` failed with `error`.
  case stepFailed(path: String, error: MoveStepError)
  /// Gatekeeper did not accept the copy at `path`, so it keeps its quarantine attribute.
  case quarantineKept(path: String)
  /// A newer copy is installed at `path`, so this copy stays.
  case newerInstalled(path: String)
}

/// Moves a copy opened outside the Applications folders into one, as the person's answer to the
/// move question asks:
///
/// - **Where.** A copy already installed is the one replaced or given way to, so the Mac never
///   holds two. Without one, the shared folder when this user can write to it, else the login
///   home's, made when missing.
/// - **A copy already there.** A newer one is never replaced: it opens instead. An older one, or
///   the same version, is replaced and goes to the Trash. One that is open is left alone.
/// - **The copy.** Made beside the destination under a hidden name, then renamed into place, so
///   the destination never holds half a bundle.
/// - **The quarantine attribute** comes off the copy only when Gatekeeper accepts it, and stays
///   for macOS to decide otherwise.
/// - **After.** The copy in Applications opens once this process ends, and the folder this copy
///   was opened from goes to the Trash. A translocated copy opened from its installed place is not
///   copied: it only loses its quarantine attribute and opens again.
public func moveToApplications(
  _ request: MoveRequest, system: some MoveSystem
) -> (outcome: MoveOutcome, notes: [MoveNote]) {
  var notes: [MoveNote] = []
  let locations = request.locations
  let destination: String
  if let found = locations.all.first(where: system.exists) {
    destination = found
  } else if system.isWritable(InstalledLocations.sharedFolder) {
    destination = locations.shared
  } else if let folder = locations.personalFolder, let personal = locations.personal {
    if !system.exists(folder) {
      do { try system.makeFolder(folder) } catch {
        notes.append(.stepFailed(path: folder, error: error))
      }
    }
    guard system.isWritable(folder) else { return (.failed(.noFolder), notes) }
    destination = personal
  } else {
    return (.failed(.noFolder), notes)
  }
  let pid = request.processID
  func openThen(_ outcome: MoveOutcome) -> MoveOutcome {
    do {
      try system.open(destination, after: pid)
      return outcome
    } catch {
      notes.append(.stepFailed(path: destination, error: error))
      return .failed(.openFailed)
    }
  }

  if PathNames(destination) == PathNames(request.bundle) {
    clearQuarantine(destination, system: system, notes: &notes)
    return (openThen(.moved(app: destination)), notes)
  }
  let replacing = system.exists(destination)
  if replacing {
    if let ours = system.version(of: request.bundle), let theirs = system.version(of: destination),
      theirs > ours
    {
      notes.append(.newerInstalled(path: destination))
      return (openThen(.newerInstalled(app: destination)), notes)
    }
    if system.isOpen(destination) { return (.failed(.installedOpen), notes) }
  }

  let folder = String(destination.dropLast(locations.appName.count + 1))
  let staging = join(folder, ".\(locations.appName).moving.\(pid)")
  let replaced = join(folder, ".\(locations.appName).replaced.\(pid)")
  if system.exists(staging) { try? system.remove(staging) }
  do { try system.copy(request.bundle, to: staging) } catch {
    notes.append(.stepFailed(path: staging, error: error))
    try? system.remove(staging)
    return (.failed(.copyFailed), notes)
  }
  clearQuarantine(staging, system: system, notes: &notes)
  if replacing {
    do { try system.rename(destination, to: replaced) } catch {
      notes.append(.stepFailed(path: destination, error: error))
      try? system.remove(staging)
      return (.failed(.replaceFailed), notes)
    }
  }
  do { try system.rename(staging, to: destination) } catch {
    notes.append(.stepFailed(path: destination, error: error))
    if replacing { try? system.rename(replaced, to: destination) }
    try? system.remove(staging)
    return (.failed(replacing ? .replaceFailed : .copyFailed), notes)
  }
  if replacing {
    do { try system.trash(replaced) } catch {
      notes.append(.stepFailed(path: replaced, error: error))
      try? system.remove(replaced)
    }
  }
  let outcome = openThen(.moved(app: destination))
  if case .moved = outcome {
    do { try system.trash(request.bundle) } catch {
      notes.append(.stepFailed(path: request.bundle, error: error))
    }
  }
  return (outcome, notes)
}

/// Takes the quarantine attribute off `bundle` only when Gatekeeper accepts it.
private func clearQuarantine(_ bundle: String, system: some MoveSystem, notes: inout [MoveNote]) {
  guard system.isQuarantined(bundle) else { return }
  guard system.gatekeeperAccepts(bundle) else {
    notes.append(.quarantineKept(path: bundle))
    return
  }
  do { try system.removeQuarantine(bundle) } catch {
    notes.append(.stepFailed(path: bundle, error: error))
  }
}
