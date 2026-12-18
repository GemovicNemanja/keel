import Foundation
import KeelYAML
import Testing

@testable import KeelSettings

// What the settings cases cannot state: numbers in any exponent range, the comment block's edges,
// escapes, refusals before any edit, and a write that fails and is made later.
@Suite struct WriterTests {
  func writer(_ profile: String = "one-line-with-dates", plain: String? = nil) throws
    -> SettingsWriter
  {
    SettingsWriter(reader: try reader(profile), plain: plain)
  }

  func apply(_ writer: SettingsWriter, _ text: String, _ edits: [SettingsEdit]) throws -> String {
    String(decoding: try writer.apply(edits, to: Array(text.utf8)), as: UTF8.self)
  }

  @Test func writesNumbersWithoutAnExponent() throws {
    let writer = try writer()
    let cases: [(Double, String)] = [
      (1e16, "10000000000000000.0"), (1.5e17, "150000000000000000.0"), (1e-5, "0.00001"),
      (-2.5e-7, "-0.00000025"), (0.5, "0.5"), (2, "2.0"), (-1e16, "-10000000000000000.0"),
      (123.25, "123.25"),
    ]
    for (number, text) in cases {
      #expect(writer.decimal(number) == text)
      #expect(Double(text) == number, "\(text) reads back")
    }
    // However many digits it takes, the reader reads it back as the same double.
    let huge = SettingsEdit(path: ["a", "b"], change: .set(.number(1e300)))
    let written = try apply(writer, "a:\n  x: 1\n", [huge])
    #expect(written == "a:\n  x: 1\n  b: 1" + String(repeating: "0", count: 300) + ".0\n")
  }

  @Test func wrapsTheCommentBlockAtEightyScalars() {
    let exactly = String(repeating: "a", count: 76)
    #expect(SettingsWriter.comment([exactly + " b"], indent: 2) == ["  # " + exactly, "  # b"])
    #expect(SettingsWriter.comment([String(exactly.dropFirst()) + " b"], indent: 2).count == 2)
    #expect(SettingsWriter.comment(["a " + String(exactly.dropFirst(2))], indent: 2).count == 1)
    // Scalars, not bytes: 76 two-byte letters still fit.
    let accented = String(repeating: "\u{e9}", count: 76)
    #expect(SettingsWriter.comment([accented], indent: 2) == ["  # " + accented])
    #expect(SettingsWriter.comment([], indent: 4).isEmpty)
    #expect(SettingsWriter.comment(["one", "two"], indent: 0) == ["# one", "# two"])
  }

  @Test func escapesEveryControlCharacter() {
    #expect(SettingsWriter.quoted("\u{1f}\u{0}\r") == #""\u001f\u0000\u000d""#)
    #expect(SettingsWriter.quoted("caf\u{e9} \u{1F600}") == "\"caf\u{e9} \u{1F600}\"")
  }

  @Test func readsTheFileBeforeAnyEdit() throws {
    let writer = try writer()
    let refused = caught { () throws(SettingsEditError) in
      try writer.apply([], to: Array("a: yes\n".utf8))
    }
    guard case .unreadable(let error)? = refused else {
      Issue.record("not refused as unreadable: \(String(describing: refused))")
      return
    }
    #expect(error.kind == .ambiguousScalar && error.span == 3..<6)
    let untouched = try apply(writer, "a: 1  # kept\n", [])
    #expect(untouched == "a: 1  # kept\n")
    #expect(
      caught { () throws(SettingsEditError) in
        try writer.apply([SettingsEdit(path: [], change: .remove)], to: Array("a: 1\n".utf8))
      } == .blocked(path: []))
  }

  @Test func quotesEveryTextWhenThePlainPatternDoesNotCompile() throws {
    let writer = try writer(plain: "(")
    let edit = SettingsEdit(path: ["a", "b"], change: .set(.text("auto")))
    let written = try apply(writer, "a:\n  x: 1\n", [edit])
    #expect(written == "a:\n  x: 1\n  b: \"auto\"\n")
  }

  @Test func readsAPlainTextUnderTheProfile() throws {
    // A plain date reads as a string under one profile and must be quoted under the other.
    let edit = SettingsEdit(path: ["a", "day"], change: .set(.text("2026-12-01")))
    let plain = try apply(writer(), "a:\n  x: 1\n", [edit])
    #expect(plain == "a:\n  x: 1\n  day: 2026-12-01\n")
    let quoted = try apply(writer("multi-line-with-null"), "a:\n  x: 1\n", [edit])
    #expect(quoted == "a:\n  x: 1\n  day: \"2026-12-01\"\n")
  }

  @Test func makesAFailedWriteLater() throws {
    let writer = try writer("multi-line-with-null")
    let file = Array("a:\n  x: 1\n  m:\n    k: [p]\n".utf8)
    let held = try writer.hold([["a", "x"], ["a", "m"], ["a", "x", "deeper"], ["b"]], in: file)
    #expect(held.map(\.path) == [["a", "x"], ["a", "m"], ["a", "x", "deeper"], ["b"]])
    let later = Array("# Edited.\na:\n  m:\n    k:\n      - p\n  x: 1  # mine\n".utf8)
    let unchanged = try writer.due(held, in: later)
    #expect(unchanged == [["a", "x"], ["a", "m"], ["a", "x", "deeper"], ["b"]])
    let changed = try writer.due(held, in: Array("a:\n  x: 1\n  m:\n    q: [p]\n".utf8))
    #expect(changed == [["a", "x"], ["a", "x", "deeper"], ["b"]])
    #expect(
      caught { () throws(SettingsEditError) in try writer.hold([["a"]], in: Array("a: [\n".utf8)) }
        != nil)
    #expect(
      caught { () throws(SettingsEditError) in try writer.due(held, in: Array("a: [\n".utf8)) }
        != nil)
  }

  @Test func comparesYAMLValuesByKind() {
    #expect(same(nil, nil) && !same(nil, .null) && same(.null, .null))
    #expect(same(.string("e\u{301}"), .string("e\u{301}")))
    #expect(!same(.string("\u{e9}"), .string("e\u{301}")))
    #expect(!same(.integer(1), .number(1)))
    #expect(same(.mapping([]), .mapping([])) && !same(.mapping([]), .sequence([])))
  }

  @Test func combinesWithNoScopeTaken() throws {
    let key = try entry(
      #"""
      {"key": "a.b", "class": "preference", "combine": "most_specific",
       "type": {"kind": "boolean"}, "default": false, "scopes": ["global"],
       "comment": {"what": "w", "example": "e", "why": "y"}, "test": "t"}
      """#)
    #expect(key.value(in: [["agent"]]) { _ in .boolean(true) } == .boolean(false))
    #expect(key.value(in: [["agent", "global"]]) { _ in .boolean(true) } == .boolean(true))
  }
}
