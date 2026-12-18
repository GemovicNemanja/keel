import Foundation
import ServiceManagement

/// What macOS reports for a login item, as `SMAppService.Status` names it.
public enum LoginItemStatus: Hashable, Sendable {
  /// Never registered, or unregistered since.
  case notRegistered
  /// Registered and switched on: macOS opens the app at login.
  case enabled
  /// Registered, but switched off by the person in Login Items, or waiting for them to allow it.
  case requiresApproval
  /// macOS found no such item, as after an error.
  case notFound
  /// A status macOS added after this package was written.
  case unknown

  /// Whether the item is registered, switched on or off; nil for an unknown status.
  public var isRegistered: Bool? {
    switch self {
    case .enabled, .requiresApproval: true
    case .notRegistered, .notFound: false
    case .unknown: nil
    }
  }
}

/// Why macOS refused to register or unregister a login item: the error's domain and code.
public struct LoginItemError: Error, Hashable, Sendable {
  /// The error's domain, such as `SMAppServiceErrorDomain`.
  public var domain: String
  /// The error's code in that domain.
  public var code: Int

  /// The error of `domain` and `code`.
  public init(domain: String, code: Int) {
    self.domain = domain
    self.code = code
  }
}

/// A login item as the platform provides it: `MainAppLoginItem`, or a stand-in in tests, so no
/// test registers a real login item.
@MainActor
public protocol LoginItemService: AnyObject {
  /// What macOS reports for the item. Reading it points the item at this copy's bundle.
  var status: LoginItemStatus { get }
  /// Registers the item; throws when macOS refuses.
  func register() throws(LoginItemError)
  /// Unregisters the item; throws when macOS refuses.
  func unregister() throws(LoginItemError)
}

/// The app's own login item, `SMAppService.mainApp`, which opens the app at login.
@MainActor
public final class MainAppLoginItem: LoginItemService {
  /// The running app's login item.
  public init() {}

  /// What macOS reports for the app's login item.
  public var status: LoginItemStatus {
    switch SMAppService.mainApp.status {
    case .notRegistered: .notRegistered
    case .enabled: .enabled
    case .requiresApproval: .requiresApproval
    case .notFound: .notFound
    @unknown default: .unknown
    }
  }

  /// Registers the app as a login item; throws macOS's refusal.
  public func register() throws(LoginItemError) {
    do { try SMAppService.mainApp.register() } catch { throw Self.refusal(error) }
  }

  /// Unregisters the app's login item; throws macOS's refusal.
  public func unregister() throws(LoginItemError) {
    do { try SMAppService.mainApp.unregister() } catch { throw Self.refusal(error) }
  }

  private static func refusal(_ error: any Error) -> LoginItemError {
    let error = error as NSError
    return LoginItemError(domain: error.domain, code: error.code)
  }
}

/// A step `LoginItemKeeper.follow(_:)` asked of macOS, and its refusal, if any.
public struct LoginItemStep: Hashable, Sendable {
  /// Which step.
  public enum Action: Hashable, Sendable {
    /// Register the item.
    case register
    /// Unregister the item.
    case unregister
  }

  /// The step asked for.
  public var action: Action
  /// macOS's refusal, or nil when it accepted the step.
  public var error: LoginItemError?

  /// The step `action`, refused with `error` or accepted.
  public init(action: Action, error: LoginItemError?) {
    self.action = action
    self.error = error
  }
}

/// Keeps a login item in step with an app's setting. Only an installed copy touches the item, not
/// even to read its status: macOS points the item at whichever copy last asked about it, so a copy
/// in a build folder that later goes away would leave nothing to open at login. A status macOS
/// can't name changes nothing. An item the person switched off in Login Items counts as
/// registered, so only they switch it back on. A step is asked for at most once per value of the
/// setting, so a refused registration is not repeated until the setting changes.
@MainActor
public final class LoginItemKeeper {
  private let service: any LoginItemService
  private let placement: Placement
  /// The setting's value the item was last brought in step with or asked to follow.
  private var asked: Bool?
  /// What macOS reported, read at the first `follow(_:)` and after each step; nil before.
  public private(set) var status: LoginItemStatus?
  /// macOS's refusal of the last registration asked for, until a step succeeds.
  public private(set) var refusal: LoginItemError?

  /// A keeper of `service` for the copy at `placement`.
  public init(service: any LoginItemService, placement: Placement) {
    self.service = service
    self.placement = placement
  }

  /// Brings the item in step with the setting's value `wanted`, and answers the step asked of
  /// macOS, or nil when none was. Call it at launch and whenever the setting may have changed.
  @discardableResult
  public func follow(_ wanted: Bool) -> LoginItemStep? {
    guard placement.isInstalled else { return nil }
    let current = status ?? service.status
    status = current
    guard let registered = current.isRegistered else { return nil }
    if registered == wanted {
      asked = wanted
      return nil
    }
    guard asked != wanted else { return nil }
    asked = wanted
    var error: LoginItemError?
    do {
      if wanted { try service.register() } else { try service.unregister() }
    } catch let refused {
      error = refused
    }
    status = service.status
    refusal = wanted ? error : nil
    return LoginItemStep(action: wanted ? .register : .unregister, error: error)
  }
}
