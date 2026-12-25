# Agent rules — KeelMacEdge

`KeelMacEdge` holds the Mac app's edges with the system: a global hotkey kept in step with a setting, the menu bar extra's panel opened, closed and toggled as the menu bar does it, the app's own login item kept in step with a setting, where a copy of the app runs from, moving a copy opened elsewhere into Applications, and a menu bar app's windows;
the shell's plumbing: the launch (login launch, accessory, URLs, arguments that run instead), signals, the interface's clock, System Settings panes, the pasteboard, the folder panel, the presence step and the helper panel a person drags the app from into a System Settings list.
It implements the `KeelMacEdge` row of `PLAN.md` §2.1: the hotkey and the window management copied from an existing Swift shell, and the login item rules, the placement and the move ported from a Rust implementation with their cases. The window management implements `spec/windows/README.md` (record 0010); everything else has no spec area: its contract is its public API.

## Purpose

- `HotKey` (key and modifiers) and its `chord`: the table of letters, digits, F1 to F12 and the space bar as the hot key API names them. `HotKeyFollower.follow(_:)` registers, replaces or clears one shortcut and reports a refusal once per value. `CarbonHotKey`: `RegisterEventHotKey`, exclusive, on the application's event target.
- `MenuBarPanel`: opens, closes and toggles the panel a window-style menu bar extra presents, as a click on the icon does, so the icon's next click still works. From macOS 27 through the status item's session (selectors looked up with `responds(to:)`), before it by closing the panel and turning the button off, or pressing the button once.
  An open that asks again is retried a tenth of a second apart, 20 steps by default, and reports whether the panel showed. `close(afterBringingForward:)` closes only after the window a row opened came forward. The menu's shortcut is a `HotKeyFollower` whose press calls `toggle()`.
- `LoginItemKeeper.follow(_:)`: the login item rules. Only an installed copy touches the item, not even to read its status; a status macOS can't name changes nothing; an item switched off in Login Items counts as registered; one step per value of the setting, so a refusal is not repeated until the setting changes. `MainAppLoginItem` is `SMAppService.mainApp`.
- `Placement(origin:locations:buildFolders:)`: installed (either Applications folder), a build folder, or elsewhere, judged by path names as written; a translocated copy is never installed. `BundleOrigin.main()` asks Security where a translocated copy was opened from.
- `moveToApplications(_:system:)`: where to, never over a newer copy, an older or equal one to the Trash, a staged copy renamed into place, the quarantine attribute off only when Gatekeeper accepts the copy, the moved copy opened once this process ends. `ApplicationsMoveSystem` is the platform's side.
- Windows: `WindowFollower.follow(_:origin:)` opens one window per `WindowSurface`, draws each `WindowSnapshot`'s `WindowView` through one root (`WindowHost`), fits it by `WindowPlacement` with the app's `WindowBounds`, refits at the next turn (`WindowRefits`), brings it forward, closes it only when a snapshot names it closed, and hands the keyboard on.
  `WindowFront` re-keys a window raised while the app was inactive and keeps the window a system dialog is for above other apps until `answered()`. `ActionOrigin.window(of:now:)` names the window of the press being handled.
- Launch: `LaunchEvent` (`launchedAtLogin(_:)` from the launch's Apple event, `isAccessory(_:)` for `LSUIElement`, `runCommandInstead(_:_:)`, `menuBarInsertion(_:)` for `MenuBarExtra(isInserted:)`, whose removal from the menu bar changes nothing) and `AppLaunchDelegate`, which reports the launch and hands on each URL. `ProcessSignals.ignoreBrokenPipe()`.
- `AppClock`: the one `now()`, pinned by snapshots, and `onSystemDay(_:relativeTo:calendar:systemNow:)` for the system's relative date formatters. `SettingsPane` (`url`), `Pasteboard.copy(_:to:)`, `FolderPanel` (`start(for:home:isFolder:)`, `holdsSheet`, `host(_:)`, `choose(startingAt:over:chosen:)`).
- `PresenceStep.confirm(reason:timeout:allowsPassword:evaluator:)`: biometry, then the password only when biometry falls back to it and the app allows it, within one bound; `SystemPresenceEvaluator` is LocalAuthentication's dialog, invalidated when its time passes.
- The helper panel: `AppBundleDrag` (the outer app bundle a drag carries), `HelperPanelPlacement` (beside another app's window, following it until the person moves the panel), `HelperPanelPresenting` and `HelperPanelFollower`, `FloatingHelperPanel` (borderless, non-activating, never key), `FileDragSource`.

## Boundaries

- **Platforms:** Darwin only: Carbon (HIToolbox), ServiceManagement, AppKit (`NSWorkspace`, `NSStatusItem`, `NSWindow`, `NSEvent`), SwiftUI (the window's `NSHostingView`), LocalAuthentication, CoreServices (Apple event constants), Synchronization, Foundation and Darwin. `Package.swift` adds the target only behind `#if canImport(Darwin)`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package.
- **Sign-off gates:** Public API for every public symbol; Distribution for the login item rules, the placement and the move. Independent review for every change to the unsafe code in `CarbonHotKey.swift` and `Translocation.swift` (`AGENTS.md` §7).
- What stays in each consumer: which rows close the menu, setting `MenuBarPanel.shown` as its menu moves into its panel, the settings and how a shortcut is written in them, the words of the move question and of every note, the dialog's reason and every sentence of the helper panel, the app's name and build folders, the login home, the home folder, what launch arguments mean, the presence bound,
  and when to ask; each window's content, title and close, when to raise or close one, the bound, margin and cascade step (from its design), its appearance, and closing its menu bar panel after the raise.

## Public API

- `HotKey` (`Key`, `Modifiers`, `chord`), `HotKeyChord`, `HotKeyRegistering`, `HotKeyFollower`, `HotKeyFollowing`, `CarbonHotKey` (`defaultSignature`).
- `MenuBarPanel` (`shown`, `defaultAttempts`, `open(attempts:report:)`, `toggle(attempts:report:)`, `close()`, `close(afterBringingForward:)`, and the steps `open(_:statusItems:openers:)`, `toggle(_:statusItems:openers:)`, `close(_:statusItems:)`, `isShowing(_:statusItems:)`, `openers(of:)`, `statusItems()`), `MenuBarPanelClosing` (`NSWindow`), `MenuBarPanelOpening` (`NSStatusItem`).
- `LoginItemStatus` (`isRegistered`), `LoginItemError`, `LoginItemService`, `MainAppLoginItem`, `LoginItemKeeper` (`follow(_:)`, `status`, `refusal`), `LoginItemStep`.
- `InstalledLocations` (`sharedFolder`, `shared`, `personalFolder`, `personal`, `all`), `BuildFolder`, `Placement` (`isInstalled`, `offersMove`, `bundle`), `BundleOrigin` (`main()`, `of(bundle:)`).
- `BundleVersion`, `MoveSystem`, `MoveStepError`, `MoveRequest`, `MoveFailure`, `MoveOutcome`, `MoveNote`, `moveToApplications(_:system:)`, `ApplicationsMoveSystem`.
- `WindowFollower` (`init(surfaces:bounds:)`, `follow(_:origin:)`, `anyOpen`, its `NSWindowDelegate` methods), `WindowSurface`, `WindowView`, `WindowSnapshot`, `WindowBounds`, `WindowFront` (`shared`, `answered()`), `ActionOrigin` (`window(of:now:)`).
- `LaunchEvent`, `AppLaunchDelegate` (`launched(atLogin:)`, `open(_:)`), `ProcessSignals`, `AppClock` (`now()`, `pinned`, `pin(_:)`, `onSystemDay`), `SettingsPane`, `Pasteboard`, `FolderPanel`.
- `PresenceMethod`, `PresencePolicy`, `PresenceFailure` (`isCancellation`), `PresenceEvaluating`, `PresenceStep` (`confirm`, `fallsBackToPassword(_:)`, `isCancellation(_:)`), `SystemPresenceEvaluator`.
- `AppBundleDrag`, `HelperPanelPlacement` (`Step`, `gap`, `margin`, `interval`, `smallest`, `systemSettings`), `HelperPanelPresenting`, `HelperPanelFollower`, `FloatingHelperPanel`, `FileDragSource`.

## Availability

- Nothing newer than macOS 15. The menu bar's macOS 27 session is reached through selectors it answers, never declared, so the macOS 15 path is taken wherever they are absent; `MenuBarPanelSteps` drives both through stand-in openers.
  `SMAppService` is from macOS 13; the hot key API from 10.0, `kEventHotKeyExclusive` from 10.5; `NSHostingView.safeAreaRegions` from 13.3; `Mutex` from 15; `MenuBarExtra` from 13; LocalAuthentication's biometry error codes from 10.13. The window management calls no undeclared selector.
- `SecTranslocateIsTranslocatedURL` and `SecTranslocateCreateOriginalPathForURL` have no header in the SDK and are looked up by name in Security; where a macOS drops them, a copy counts as opened from where it runs.

## Test expectations

- `Tests/KeelMacEdgeTests/`. Stand-ins replace the hot key API, `SMAppService` and every move step, so the default suites register no shortcut or login item and copy, trash or open nothing: the key table, the follower, every login item rule, the placement cases and every move path.
- `MenuBarPanelSteps` drives opening, closing and toggling through a stand-in panel and stand-in openers that ask for the session or only press, the retries through a stand-in schedule, and the shortcut's toggle through the stand-in registrar; no test puts anything in the menu bar. The session path on a real status item is the consumer's walk.
- `MoveSystemTests` runs the platform's file steps on a disposable folder; Gatekeeper, the Trash and `open` are reached by no test.
- `WindowPlacementTests` computes every frame on invented screens; `WindowFrontTests` raises, re-keys and lifts stand-in windows with the activation stubbed; `WindowFollowerTests` follows snapshots with windows made deferred and never ordered, through an injected `bring` that records each arrival, so no window reaches the window server and the app is never activated.
- `ShellPlumbingTests` reads `SIGPIPE`'s disposition from the kernel's process table and writes to a closed socket; reads constructed launch events; pins the clock in a serialized suite and moves days in a named zone against a given system now; walks the folder panel's start over a stand-in and a disposable folder.
  `LaunchAndPresenceTests` copies to a uniquely named pasteboard, drives a recording `AppLaunchDelegate`, and runs every presence path through a scripted evaluator. `HelperPanelTests` covers the drag, every placement case, the window list and the follower. No test shows the dialog, the folder panel or the helper panel.
- With `KEEL_MACOS_TESTS=1` (`make test-macos`): `MacOSMoveSystemTests` runs `ditto` and `xattr` on a disposable folder whose scratch bundles are never named `.app` (`AGENTS.md` §6).
  It also ends a tool past its bound and kills one that ignores the request to end, reads the running apps without changing them, and checks the translocation lookup; `MacOSHotKeyTests` registers Control-Option-Shift-Command-F12 for a moment, with no app on screen, and unregisters it.

## Gotchas

- Reading `SMAppService.mainApp.status` points the item at the reading copy's bundle, so `LoginItemKeeper` reads nothing from a copy that is not installed.
- `RegisterEventHotKey` refuses a combination this app already holds, even through another `CarbonHotKey`; each instance's handler passes on presses of other instances' shortcuts.
- Release a `CarbonHotKey` on the main actor: its deinit unregisters through Carbon, which is not thread-safe.
- Swift Testing's `#expect(a == 875 - 80)` evaluates the right side as an `Int` and compares it unequal to a `CGFloat`; write the expected value as a `CGFloat`.
- A presence evaluation answers once (`ReplyOnce`): the reply and the timeout race, and the loser reaches no one; the timeout invalidates the context.
- Placement compares paths as written: an app passes the bundle's path and the login home as the system names them, never resolved through symbolic links.
- `NSApplication.activate(ignoringOtherApps:)` is the activation a raise needs: the cooperative `activate()` is refused to an accessory app while another app is active. The SDK marks it only as to be deprecated.
- A window's hosting view keeps one root view and publishes each snapshot's content to it; a new root view runs no insertion transition. A fit asked for inside a SwiftUI update waits for the run loop's next turn.
- `WindowFollower` closes its windows only in `follow(_:)`; a test that makes windows closes them itself, with no delegate, so none outlives it.

## When to update this file

- A public symbol is added or changed, a key joins the table, a rule of the login item, a step of the move or of the presence step changes, a default bound or placement changes, or a window rule in `spec/windows/` changes.
