import KeelText
import Testing

@Suite struct InertTextTests {
  @Test func escapesControlSequencesAndKeepsWhatItIsTold() {
    let text = "plain\ttab\u{1b}[31mred\u{1b}[0m bell\u{07} del\u{7f} c1\u{85} end"
    #expect(
      InertText.escape(text, keeping: ["\t"])
        == "plain\ttab" + #"\x1b[31mred\x1b[0m bell\x07 del\x7f c1\xc2\x85 end"#)
    #expect(InertText.escape("a\tb\nc\r") == #"a\x09b\x0ac\x0d"#)
    #expect(InertText.escape("a\tb\nc\r", keeping: ["\t", "\n"]) == "a\tb\nc\\x0d")
    #expect(InertText.escape("a\u{202e}b", keeping: ["\u{202e}"]) == "a\u{202e}b")
    #expect(InertText.escape("") == "")
  }

  // The edges of the escaped set: the ends of each range escaped, `\xHH` per byte for a control
  // character and `\u{hhhh}` for the rest, and the code point just outside each end drawn as it
  // is. The cases are written out, never read from the escaper's table, so a range that moves
  // fails one.
  static let escaped: [(UInt32, String)] = [
    (0x0000, #"\x00"#), (0x001F, #"\x1f"#), (0x007F, #"\x7f"#), (0x0080, #"\xc2\x80"#),
    (0x009F, #"\xc2\x9f"#), (0x00AD, #"\u{00ad}"#), (0x034F, #"\u{034f}"#),
    (0x0600, #"\u{0600}"#), (0x0605, #"\u{0605}"#), (0x061C, #"\u{061c}"#),
    (0x06DD, #"\u{06dd}"#), (0x070F, #"\u{070f}"#), (0x0890, #"\u{0890}"#),
    (0x0891, #"\u{0891}"#), (0x08E2, #"\u{08e2}"#), (0x115F, #"\u{115f}"#),
    (0x1160, #"\u{1160}"#), (0x17B4, #"\u{17b4}"#), (0x17B5, #"\u{17b5}"#),
    (0x180B, #"\u{180b}"#), (0x180F, #"\u{180f}"#), (0x200B, #"\u{200b}"#),
    (0x200F, #"\u{200f}"#), (0x2028, #"\u{2028}"#), (0x202E, #"\u{202e}"#),
    (0x2060, #"\u{2060}"#), (0x2066, #"\u{2066}"#), (0x206F, #"\u{206f}"#),
    (0x3164, #"\u{3164}"#), (0xFE00, #"\u{fe00}"#), (0xFE0F, #"\u{fe0f}"#),
    (0xFEFF, #"\u{feff}"#), (0xFFA0, #"\u{ffa0}"#), (0xFFF0, #"\u{fff0}"#),
    (0xFFFB, #"\u{fffb}"#), (0x110BD, #"\u{110bd}"#), (0x110CD, #"\u{110cd}"#),
    (0x13430, #"\u{13430}"#), (0x1343F, #"\u{1343f}"#), (0x1BCA0, #"\u{1bca0}"#),
    (0x1BCA3, #"\u{1bca3}"#), (0x1D173, #"\u{1d173}"#), (0x1D17A, #"\u{1d17a}"#),
    (0xE0000, #"\u{e0000}"#), (0xE0001, #"\u{e0001}"#), (0xE007F, #"\u{e007f}"#),
    (0xE0FFF, #"\u{e0fff}"#),
  ]

  static let kept: [UInt32] = [
    0x0020, 0x007E, 0x00A0, 0x00AC, 0x00AE, 0x0300, 0x0301, 0x034E, 0x0350, 0x05FF, 0x0606,
    0x061B, 0x061D, 0x06DC, 0x06DE, 0x070E, 0x0710, 0x088F, 0x0892, 0x08E1, 0x08E3, 0x115E,
    0x1161, 0x17B3, 0x17B6, 0x180A, 0x1810, 0x200A, 0x2010, 0x2027, 0x202F, 0x205F, 0x2070,
    0x20E3, 0x3163, 0x3165, 0xFDFF, 0xFE10, 0xFEFE, 0xFF00, 0xFF9F, 0xFFA1, 0xFFEF, 0xFFFC,
    0x110BC, 0x110BE, 0x110CC, 0x110CE, 0x1342F, 0x13440, 0x1D172, 0xE1000, 0x1BC9F, 0x1BCA4,
    0x1D17B, 0xDFFFF,
  ]

  @Test(arguments: escaped)
  func escapesEachEndOfEachRange(_ code: UInt32, _ expected: String) throws {
    let scalar = try #require(Unicode.Scalar(code))
    #expect(InertText.escape("a\(Character(scalar))b") == "a\(expected)b")
  }

  @Test(arguments: kept)
  func keepsTheCodePointsJustOutside(_ code: UInt32) throws {
    let text = "a\(Character(try #require(Unicode.Scalar(code))))b"
    #expect(InertText.escape(text) == text)
  }

  // A bidirectional override can't make text read in an order it doesn't hold, a joined
  // sequence shows its parts with the joiner escaped between them, and a combining mark stays on
  // its letter.
  @Test func showsInvisibleCharactersWhereTheySit() {
    let cases: [(String, String)] = [
      ("invoice\u{202e}fdp.exe", #"invoice\u{202e}fdp.exe"#),
      (
        "\u{1f468}\u{200d}\u{1f469}\u{200d}\u{1f467}",
        "\u{1f468}" + #"\u{200d}"# + "\u{1f469}" + #"\u{200d}"# + "\u{1f467}"
      ),
      ("\u{2066}\u{202e}x\u{2069}\u{feff}", #"\u{2066}\u{202e}x\u{2069}\u{feff}"#),
      ("bell\u{07}\u{200b}end", #"bell\x07\u{200b}end"#),
      ("cafe\u{0301} \u{0915}\u{094d}\u{0937}", "cafe\u{0301} \u{0915}\u{094d}\u{0937}"),
    ]
    for (input, expected) in cases {
      #expect(InertText.escape(input) == expected)
    }
  }

  @Test(arguments: [
    ("https://example.test/x", true), ("HTTP://example.test", true),
    ("mailto:a@example.test", true),
    ("file:///top/notes.md", false), ("javascript:run()", false), ("relative/path.md", false),
    ("#anchor", false), ("", false), (" https://example.test", false), ("java\tscript:x", false),
    ("1http://example.test", false), ("ht\u{0301}tp://example.test", false), (":x", false),
  ])
  func followsOnlyTheSchemesItIsGiven(_ destination: String, _ allowed: Bool) {
    #expect(InertText.allowsLink(destination, schemes: ["http", "https", "mailto"]) == allowed)
  }

  @Test func followsNoLinkWithNoSchemes() {
    #expect(!InertText.allowsLink("https://example.test", schemes: []))
    #expect(InertText.allowsLink("x-app+v1.2:open", schemes: ["x-app+v1.2"]))
  }
}
