import Carbon.HIToolbox

/// A global keyboard shortcut: one key and the modifiers held with it. An app reads it from its own
/// setting and hands it to a `HotKeyFollower`.
public struct HotKey: Hashable, Sendable {
  /// The keys a shortcut may use: those whose virtual key code is the same on every keyboard
  /// layout macOS ships for them, by position.
  public enum Key: Hashable, Sendable {
    /// A letter from `a` to `z`, in either case.
    case letter(Character)
    /// A digit from 0 to 9 on the main keyboard.
    case digit(Int)
    /// A function key from F1 to F12.
    case function(Int)
    /// The space bar.
    case space
  }

  /// The modifier keys held with the key.
  public struct Modifiers: OptionSet, Hashable, Sendable {
    /// The value's bits, one per modifier.
    public let rawValue: Int
    /// Modifiers from their bits.
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// The Control key.
    public static let control = Modifiers(rawValue: 1 << 0)
    /// The Option key.
    public static let option = Modifiers(rawValue: 1 << 1)
    /// The Shift key.
    public static let shift = Modifiers(rawValue: 1 << 2)
    /// The Command key.
    public static let command = Modifiers(rawValue: 1 << 3)
  }

  /// The key.
  public var key: Key
  /// The modifiers held with it.
  public var modifiers: Modifiers

  /// The shortcut of `key` with `modifiers`.
  public init(key: Key, modifiers: Modifiers) {
    self.key = key
    self.modifiers = modifiers
  }

  /// The shortcut as the hot key API takes it, or nil for a key outside the table: a letter
  /// outside `a` to `z`, a digit outside 0 to 9, or a function key outside F1 to F12.
  public var chord: HotKeyChord? {
    let code: Int?
    switch key {
    case .letter(let letter):
      let scalars = Array(letter.lowercased().unicodeScalars)
      let position = scalars.count == 1 ? Int(scalars[0].value) - 0x61 : -1
      code = HotKey.letters.indices.contains(position) ? HotKey.letters[position] : nil
    case .digit(let digit):
      code = HotKey.digits.indices.contains(digit) ? HotKey.digits[digit] : nil
    case .function(let number):
      code = HotKey.functions.indices.contains(number - 1) ? HotKey.functions[number - 1] : nil
    case .space:
      code = kVK_Space
    }
    guard let code else { return nil }
    var mask = 0
    if modifiers.contains(.control) { mask |= controlKey }
    if modifiers.contains(.option) { mask |= optionKey }
    if modifiers.contains(.shift) { mask |= shiftKey }
    if modifiers.contains(.command) { mask |= cmdKey }
    return HotKeyChord(keyCode: UInt32(code), modifiers: UInt32(mask))
  }

  /// The letters' key codes in the alphabet's order.
  private static let letters = [
    kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
    kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
    kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
    kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
  ]
  private static let digits = [
    kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
    kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
  ]
  private static let functions = [
    kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
    kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
  ]
}

/// A shortcut as the hot key API takes it: a virtual key code and Carbon's modifier mask.
public struct HotKeyChord: Hashable, Sendable {
  /// The virtual key code (`kVK_…`).
  public var keyCode: UInt32
  /// Carbon's modifier mask (`cmdKey`, `optionKey`, `shiftKey`, `controlKey`).
  public var modifiers: UInt32

  /// The chord of `keyCode` with `modifiers`.
  public init(keyCode: UInt32, modifiers: UInt32) {
    self.keyCode = keyCode
    self.modifiers = modifiers
  }
}

/// What registers one global shortcut: `CarbonHotKey`, or a stand-in in tests, so no test
/// registers a real shortcut.
@MainActor
public protocol HotKeyRegistering: AnyObject {
  /// Registers `chord`, calling `pressed` on the main actor at each press, in place of whatever
  /// this registrar held before; false when the system refused it, as for a combination another
  /// app holds.
  func register(_ chord: HotKeyChord, pressed: @escaping @MainActor () -> Void) -> Bool
  /// Unregisters the shortcut this registrar holds, if any.
  func unregister()
}

/// What `HotKeyFollower.follow(_:)` did.
public enum HotKeyFollowing: Hashable, Sendable {
  /// The shortcut is the one followed last, so nothing changed: a refusal is never retried
  /// until the shortcut changes.
  case unchanged
  /// The shortcut is registered.
  case registered
  /// The system refused the shortcut; the app says so once.
  case refused
  /// The shortcut's key is outside the table, so nothing is registered.
  case unsupported
  /// No shortcut is wanted, and none is registered.
  case cleared
}

/// Keeps one registration in step with an app's shortcut setting: registers it when it appears or
/// changes, unregisters it when it goes, and calls the app's press handler for each press.
@MainActor
public final class HotKeyFollower {
  private let registrar: any HotKeyRegistering
  private let pressed: @MainActor () -> Void
  /// The shortcut followed last, registered or not; nil before the first and after clearing.
  public private(set) var followed: HotKey?

  /// A follower that registers through `registrar` and calls `pressed` at each press.
  public init(registrar: any HotKeyRegistering, pressed: @escaping @MainActor () -> Void) {
    self.registrar = registrar
    self.pressed = pressed
  }

  /// Follows the setting's current value, nil for no shortcut. Call it whenever the setting may
  /// have changed: the same value again does nothing.
  @discardableResult
  public func follow(_ hotKey: HotKey?) -> HotKeyFollowing {
    guard hotKey != followed else { return .unchanged }
    registrar.unregister()
    followed = hotKey
    guard let hotKey else { return .cleared }
    guard let chord = hotKey.chord else { return .unsupported }
    let pressed = self.pressed
    return registrar.register(chord) { pressed() } ? .registered : .refused
  }
}
