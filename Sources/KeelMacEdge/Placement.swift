import Foundation

/// Where an app is installed: its bundle in the Applications folder every user of the Mac
/// shares, or in the one in the login home.
public struct InstalledLocations: Hashable, Sendable {
  /// The Applications folder every user of the Mac shares.
  public static let sharedFolder = "/Applications"

  /// The bundle's name, such as `Example.app`.
  public var appName: String
  /// The login home, or nil when it is not known; the app passes it, never this package.
  public var home: String?

  /// The locations of the bundle `appName` for the login home `home`.
  public init(appName: String, home: String?) {
    self.appName = appName
    self.home = home
  }

  /// The bundle in the shared Applications folder.
  public var shared: String { join(Self.sharedFolder, appName) }

  /// The Applications folder in the login home, or nil without a home.
  public var personalFolder: String? { home.map { join($0, "Applications") } }

  /// The bundle in the login home's Applications folder, or nil without a home.
  public var personal: String? { personalFolder.map { join($0, appName) } }

  /// Both locations, the shared one first.
  public var all: [String] { [shared] + (personal.map { [$0] } ?? []) }
}

/// A folder an app's own build puts its bundle in, as the last names of the bundle's path above
/// the bundle: `["build"]`, or `["dist", "*"]`, where `*` stands for any one name. A copy there
/// never touches the login item and never offers to move.
public struct BuildFolder: Hashable, Sendable {
  /// The names, outermost first.
  public var names: [String]

  /// The folder whose path ends in `names`.
  public init(_ names: [String]) { self.names = names }

  /// Whether `parents`, the names above a bundle, end in this folder's names.
  func holds(_ parents: [String]) -> Bool {
    guard !names.isEmpty, parents.count >= names.count else { return false }
    return zip(names, parents.suffix(names.count)).allSatisfy { $0 == "*" || $0 == $1 }
  }
}

/// Where a copy of an app runs from. Paths are compared as written, name by name, so a trailing
/// slash or a doubled one makes no difference and nothing is read from the disk.
public enum Placement: Hashable, Sendable {
  /// One of the installed locations: only such a copy touches the login item.
  case installed
  /// One of the app's build folders, with the bundle's path: it never offers to move.
  case build(bundle: String)
  /// Anywhere else, with the bundle's path: it offers to move to Applications.
  case elsewhere(bundle: String)

  /// Judges the copy opened from `origin`. A copy App Translocation runs from a random read-only
  /// folder is never installed, wherever it was opened from: an item pointed at it would point
  /// into a folder that goes away, so it counts as elsewhere and offers the move, which frees it.
  public init(origin: BundleOrigin, locations: InstalledLocations, buildFolders: [BuildFolder]) {
    let names = PathNames(origin.path)
    if !origin.translocated, locations.all.contains(where: { PathNames($0) == names }) {
      self = .installed
    } else if names.names.last == locations.appName,
      buildFolders.contains(where: { $0.holds(names.names.dropLast()) })
    {
      self = .build(bundle: origin.path)
    } else {
      self = .elsewhere(bundle: origin.path)
    }
  }

  /// Whether this copy may touch the login item.
  public var isInstalled: Bool { self == .installed }

  /// Whether this copy offers, once a launch, to move to Applications.
  public var offersMove: Bool {
    if case .elsewhere = self { return true }
    return false
  }

  /// The bundle's path of a copy that is not installed.
  public var bundle: String? {
    switch self {
    case .installed: nil
    case .build(let bundle), .elsewhere(let bundle): bundle
    }
  }
}

/// Where a bundle was opened from.
public struct BundleOrigin: Hashable, Sendable {
  /// The bundle's path as the person put it: the folder it was opened from, also while App
  /// Translocation runs it from a copy elsewhere.
  public var path: String
  /// Whether App Translocation runs it from a random read-only folder rather than from `path`,
  /// as it does for a quarantined app opened where it was downloaded.
  public var translocated: Bool

  /// The origin `path`, translocated or not.
  public init(path: String, translocated: Bool) {
    self.path = path
    self.translocated = translocated
  }

  /// The running app's main bundle and where it was opened from.
  public static func main() -> BundleOrigin { of(bundle: Bundle.main.bundlePath) }

  /// The bundle at `bundle` and where it was opened from. Security's translocation calls have no
  /// header in the SDK, so they are looked up by name; where either is missing or answers an
  /// error, the bundle counts as opened from where it is.
  public static func of(bundle: String) -> BundleOrigin {
    if let original = Translocation.original(of: bundle) {
      return BundleOrigin(path: original, translocated: true)
    }
    return BundleOrigin(path: bundle, translocated: false)
  }
}

/// A path's names, without empty and `.` names, and whether it starts at the root.
struct PathNames: Equatable {
  let absolute: Bool
  let names: [String]

  init(_ path: String) {
    absolute = path.hasPrefix("/")
    names = path.split(separator: "/").map(String.init).filter { $0 != "." }
  }
}

/// `name` inside the folder `folder`.
func join(_ folder: String, _ name: String) -> String {
  folder.hasSuffix("/") ? folder + name : folder + "/" + name
}
