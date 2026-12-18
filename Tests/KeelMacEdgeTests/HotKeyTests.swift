import Carbon.HIToolbox
import Testing

@testable import KeelMacEdge

/// A registrar that records what it was asked and registers nothing with the system.
@MainActor
final class StandInRegistrar: HotKeyRegistering {
  var registered: [HotKeyChord] = []
  var unregistered = 0
  var refuses = false
  var pressed: (@MainActor () -> Void)?

  func register(_ chord: HotKeyChord, pressed: @escaping @MainActor () -> Void) -> Bool {
    registered.append(chord)
    guard !refuses else { return false }
    self.pressed = pressed
    return true
  }

  func unregister() {
    unregistered += 1
    pressed = nil
  }
}

struct HotKeyTests {
  private func chord(_ key: HotKey.Key, _ modifiers: HotKey.Modifiers = .command) -> HotKeyChord? {
    HotKey(key: key, modifiers: modifiers).chord
  }

  @Test func optionCommandOIsTheKeyAndMaskTheAPITakes() {
    #expect(
      chord(.letter("o"), [.option, .command])
        == HotKeyChord(keyCode: UInt32(kVK_ANSI_O), modifiers: UInt32(optionKey | cmdKey)))
  }

  @Test func everyKeyInTheTableHasItsOwnCode() {
    let keys: [HotKey.Key] =
      "abcdefghijklmnopqrstuvwxyz".map { .letter($0) } + (0...9).map { .digit($0) }
      + (1...12).map { .function($0) } + [.space]
    let codes = keys.compactMap { chord($0)?.keyCode }
    #expect(codes.count == keys.count, "every key has a chord")
    #expect(Set(codes).count == 26 + 10 + 12 + 1)
    #expect(chord(.letter("a"))?.keyCode == UInt32(kVK_ANSI_A))
    #expect(chord(.letter("Z"))?.keyCode == UInt32(kVK_ANSI_Z))
    #expect(chord(.digit(0))?.keyCode == UInt32(kVK_ANSI_0))
    #expect(chord(.function(1))?.keyCode == UInt32(kVK_F1))
    #expect(chord(.function(12))?.keyCode == UInt32(kVK_F12))
    #expect(chord(.space)?.keyCode == UInt32(kVK_Space))
  }

  @Test func aKeyOutsideTheTableHasNoChord() {
    for key: HotKey.Key in [
      .letter("1"), .letter("é"), .letter("ß"), .digit(-1), .digit(10), .function(0), .function(13),
    ] {
      #expect(chord(key) == nil, "\(key)")
    }
  }

  @Test func eachModifierHasItsBit() {
    #expect(chord(.space, [])?.modifiers == 0)
    #expect(chord(.space, .control)?.modifiers == UInt32(controlKey))
    #expect(chord(.space, .option)?.modifiers == UInt32(optionKey))
    #expect(chord(.space, .shift)?.modifiers == UInt32(shiftKey))
    #expect(chord(.space, .command)?.modifiers == UInt32(cmdKey))
    #expect(
      chord(.space, [.control, .option, .shift, .command])?.modifiers
        == UInt32(controlKey | optionKey | shiftKey | cmdKey))
  }

  @MainActor
  @Test func theRegistrationFollowsTheSettingAndEachPressCallsTheHandler() throws {
    let registrar = StandInRegistrar()
    var presses = 0
    let follower = HotKeyFollower(registrar: registrar) { presses += 1 }
    let first = HotKey(key: .letter("o"), modifiers: [.option, .command])
    let firstChord = try #require(first.chord)

    #expect(follower.follow(nil) == .unchanged, "nothing followed yet")
    #expect(follower.follow(first) == .registered)
    #expect(registrar.registered == [firstChord])
    #expect(follower.followed == first)
    // The same value again, as every read of the setting brings it, registers nothing more.
    #expect(follower.follow(first) == .unchanged)
    #expect(follower.follow(first) == .unchanged)
    #expect(registrar.registered.count == 1)

    registrar.pressed?()
    registrar.pressed?()
    #expect(presses == 2)

    // A new shortcut replaces it; none unregisters it and registers nothing.
    let second = HotKey(key: .function(5), modifiers: [.control, .shift])
    let secondChord = try #require(second.chord)
    #expect(follower.follow(second) == .registered)
    #expect(registrar.registered == [firstChord, secondChord])
    let unregistered = registrar.unregistered
    #expect(follower.follow(nil) == .cleared)
    #expect(registrar.unregistered == unregistered + 1)
    #expect(registrar.pressed == nil)
    #expect(registrar.registered.count == 2)
    #expect(presses == 2, "following presses nothing")
  }

  @MainActor
  @Test func aRefusedShortcutIsReportedOnceAndTriedAgainOnlyWhenItChanges() {
    let registrar = StandInRegistrar()
    registrar.refuses = true
    let follower = HotKeyFollower(registrar: registrar) {}
    let taken = HotKey(key: .letter("o"), modifiers: [.option, .command])
    #expect(follower.follow(taken) == .refused)
    for _ in 0..<3 { #expect(follower.follow(taken) == .unchanged) }
    #expect(registrar.registered.count == 1)

    let other = HotKey(key: .letter("p"), modifiers: [.option, .command])
    #expect(follower.follow(other) == .refused)
    #expect(registrar.registered.count == 2)
  }

  @MainActor
  @Test func aShortcutOutsideTheTableRegistersNothing() {
    let registrar = StandInRegistrar()
    let follower = HotKeyFollower(registrar: registrar) {}
    let held = HotKey(key: .letter("o"), modifiers: .command)
    #expect(follower.follow(held) == .registered)
    let unsupported = HotKey(key: .function(13), modifiers: .command)
    #expect(follower.follow(unsupported) == .unsupported)
    #expect(registrar.registered.count == 1)
    #expect(registrar.pressed == nil, "the earlier shortcut was unregistered")
    #expect(follower.follow(unsupported) == .unchanged)
  }
}
