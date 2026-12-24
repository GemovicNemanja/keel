import AppKit
import CoreServices
import Foundation
import SwiftUI

/// How macOS opened the app, read from the launch's Apple event while it is being handled.
public enum LaunchEvent {
  /// Whether macOS opened the app as a login item: the open-application event carries
  /// `keyAELaunchedAsLogInItem` as its property. A launch from the Finder, Spotlight, the Dock or
  /// `open` carries none, and neither does a missing event or another event. Pass
  /// `NSAppleEventManager.shared().currentAppleEvent` from `applicationDidFinishLaunching(_:)`.
  /// Throws nothing.
  public static func launchedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
    guard let event, event.eventClass == AEEventClass(kCoreEventClass),
      event.eventID == AEEventID(kAEOpenApplication)
    else { return false }
    return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
      == OSType(keyAELaunchedAsLogInItem)
  }

  /// Whether a bundle's information property list, `infoDictionary`, makes the app an accessory
  /// from the moment macOS starts it: `LSUIElement` is true, so it never takes a Dock tile or a
  /// main menu, not even for the first moments of a launch from the Finder. A menu bar app sets
  /// the key rather than changing its activation policy at run time. Throws nothing.
  public static func isAccessory(_ infoDictionary: [String: Any]?) -> Bool {
    switch infoDictionary?["LSUIElement"] {
    case let flag as Bool: flag
    case let text as String: ["1", "yes", "true"].contains(text.lowercased())
    case let number as NSNumber: number.boolValue
    default: false
    }
  }

  /// Ends the process with the exit code `command` gives for the process's `arguments`, when they
  /// ask for a step that runs instead of the app, such as an uninstall step; returns when
  /// `command` gives nil. `command` decides what the arguments mean and prints its own outcome.
  /// Call it first in the app's `init()`, before anything else starts. Throws nothing.
  public static func runCommandInstead(
    _ arguments: [String] = CommandLine.arguments, _ command: ([String]) -> Int32?
  ) {
    if let code = command(arguments) { exit(code) }
  }

  /// Whether the menu bar extra is in the menu bar, as the app's own state says, for
  /// `MenuBarExtra(isInserted:)`. The person removing the icon from the menu bar changes nothing:
  /// the app's setting decides, and the person changes it there. Throws nothing.
  public static func menuBarInsertion(_ inserted: @escaping @MainActor () -> Bool)
    -> Binding<Bool>
  {
    Binding(get: { MainActor.assumeIsolated { inserted() } }, set: { _ in })
  }
}

/// An app delegate for a menu bar app: it reports the launch, with whether macOS opened it at
/// login, once the launch's Apple event is being handled, and hands on each URL the app is asked to
/// open, as a notification's or a link's, exactly as it arrived. An app subclasses it and adopts it
/// with `@NSApplicationDelegateAdaptor`.
@MainActor
open class AppLaunchDelegate: NSObject, NSApplicationDelegate {
  /// Called once the app finished launching, with whether macOS opened it at login. Does nothing
  /// here.
  open func launched(atLogin: Bool) {}

  /// Called with each URL the app is asked to open, in order. Does nothing here.
  open func open(_ url: URL) {}

  /// Reads the launch's Apple event while it is being handled and reports the launch.
  public func applicationDidFinishLaunching(_ notification: Notification) {
    launched(atLogin: LaunchEvent.launchedAtLogin(NSAppleEventManager.shared().currentAppleEvent))
  }

  /// Hands each URL on, as it arrived.
  public func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls { open(url) }
  }
}
