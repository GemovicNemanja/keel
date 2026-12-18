import Carbon.HIToolbox

/// The hot key API: `RegisterEventHotKey` on the application's event target, exclusively, so a
/// combination another process registered first is refused rather than shared. It needs no
/// permission: the window server sends the app the press of that combination alone, and nothing
/// else typed reaches it. Each instance holds one shortcut; release it on the main actor.
@MainActor
public final class CarbonHotKey: HotKeyRegistering {
  /// The four-character code an app's hot keys carry when it names none: `Keel`.
  public static let defaultSignature: UInt32 = 0x4B65_656C

  /// The next registration's number; each instance takes its own, so its handler can tell its
  /// presses from another instance's.
  private static var nextNumber: UInt32 = 1

  private let id: EventHotKeyID
  private var pressed: (@MainActor () -> Void)?
  // SAFETY: written only on the main actor; deinit reads it after the last reference has gone,
  // when no other code can reach this instance.
  nonisolated(unsafe) private var registration: EventHotKeyRef?
  // SAFETY: as `registration`: main-actor writes, and deinit's read once nothing else can.
  nonisolated(unsafe) private var handler: EventHandlerRef?

  /// A registrar whose hot key IDs carry `signature`, a four-character code of the app's.
  public init(signature: UInt32 = CarbonHotKey.defaultSignature) {
    id = EventHotKeyID(signature: signature, id: Self.nextNumber)
    Self.nextNumber &+= 1
  }

  deinit {
    if let registration { UnregisterEventHotKey(registration) }
    if let handler { RemoveEventHandler(handler) }
  }

  /// Registers `chord` exclusively, replacing this instance's earlier shortcut; false when the
  /// press handler could not be installed or the system refused the combination.
  public func register(_ chord: HotKeyChord, pressed: @escaping @MainActor () -> Void) -> Bool {
    unregister()
    guard installHandler() else { return false }
    var reference: EventHotKeyRef?
    let status = RegisterEventHotKey(
      chord.keyCode, chord.modifiers, id, GetApplicationEventTarget(),
      OptionBits(kEventHotKeyExclusive), &reference)
    guard status == noErr, let reference else { return false }
    registration = reference
    self.pressed = pressed
    return true
  }

  /// Unregisters this instance's shortcut, if it holds one.
  public func unregister() {
    if let registration { UnregisterEventHotKey(registration) }
    registration = nil
    pressed = nil
  }

  /// Calls the press handler when `pressedID` is this instance's.
  private func press(_ pressedID: EventHotKeyID) -> Bool {
    guard pressedID.signature == id.signature, pressedID.id == id.id, let pressed else {
      return false
    }
    pressed()
    return true
  }

  /// Installs this instance's handler of hot key presses once. The application's event target
  /// calls it on the main thread; a press of another instance's shortcut passes on.
  private func installHandler() -> Bool {
    if handler != nil { return true }
    var kind = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    // SAFETY: the handler is removed in deinit, before this instance's memory goes, so the
    // unretained pointer the handler receives always names a live instance.
    let context = Unmanaged.passUnretained(self).toOpaque()
    let status = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        var pressedID = EventHotKeyID()
        let read = GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
          nil, MemoryLayout<EventHotKeyID>.size, nil, &pressedID)
        guard read == noErr else { return OSStatus(eventNotHandledErr) }
        // SAFETY: the context is the instance that installed this handler, alive until its
        // deinit removes the handler; see installHandler.
        let keys = Unmanaged<CarbonHotKey>.fromOpaque(context).takeUnretainedValue()
        let handled = MainActor.assumeIsolated { keys.press(pressedID) }
        return handled ? noErr : OSStatus(eventNotHandledErr)
      }, 1, &kind, context, &handler)
    return status == noErr
  }
}
