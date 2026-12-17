/// Text from files made inert before it is shown or returned: every character that would draw as
/// nothing, or change how the text around it reads, written as a visible escape.
public enum InertText {
  /// `text` with each control character written `\xHH` per UTF-8 byte (`\x1b`, `\xc2\x85`), and
  /// each format character, default-ignorable code point, and line or paragraph separator written
  /// `\u{hhhh}` with at least four lowercase hexadecimal digits (`\u{202e}`, `\u{e0001}`).
  /// The scalars in `kept`, such as a tab or a line feed, stay as they are.
  ///
  /// The control characters are U+0000 to U+001F and U+007F to U+009F. The others are general
  /// category `Cf` and the `Default_Ignorable_Code_Point` property of Unicode 17.0, merged, with
  /// U+2028 and U+2029: the zero-width characters, the byte-order mark, the bidirectional marks,
  /// embeddings, overrides and isolates, the variation selectors and the tag characters. The set
  /// is fixed here rather than read from the running system's Unicode tables, so every platform
  /// escapes the same characters.
  public static func escape(_ text: String, keeping kept: Set<Unicode.Scalar> = []) -> String {
    var out = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      if kept.contains(scalar) {
        out.append(scalar)
      } else if scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value) {
        for byte in String(scalar).utf8 {
          out.append(contentsOf: "\\x\(hex(byte, digits: 2))".unicodeScalars)
        }
      } else if scalar.value >= 0x80 && invisible.contains(where: { $0.contains(scalar.value) }) {
        out.append(contentsOf: "\\u{\(hex(scalar.value, digits: 4))}".unicodeScalars)
      } else {
        out.append(scalar)
      }
    }
    return String(out)
  }

  /// Whether a link to `destination` may be followed: its scheme, the letters, digits, `+`, `-`
  /// and `.` before the first `:` starting with a letter, compared without regard to case, is one
  /// of `schemes`, given in lowercase, such as `["http", "https", "mailto"]`. A destination with
  /// no scheme, or with anything else before its first `:`, is never followed.
  public static func allowsLink(_ destination: String, schemes: Set<String>) -> Bool {
    guard let colon = destination.unicodeScalars.firstIndex(of: ":") else { return false }
    let scheme = destination.unicodeScalars[..<colon]
    guard let first = scheme.first, first.isASCII, first.properties.isAlphabetic else {
      return false
    }
    let allowed = scheme.allSatisfy { scalar in
      scalar.isASCII
        && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
          || "+-.".unicodeScalars
            .contains(scalar))
    }
    return allowed && schemes.contains(String(scheme).lowercased())
  }

  private static func hex(_ value: some BinaryInteger, digits: Int) -> String {
    let text = String(value, radix: 16)
    return String(repeating: "0", count: max(0, digits - text.count)) + text
  }

  // The code points outside the control characters that the escape sets apart, as closed ranges.
  private static let invisible: [ClosedRange<UInt32>] = [
    0x00AD...0x00AD, 0x034F...0x034F, 0x0600...0x0605, 0x061C...0x061C, 0x06DD...0x06DD,
    0x070F...0x070F, 0x0890...0x0891, 0x08E2...0x08E2, 0x115F...0x1160, 0x17B4...0x17B5,
    0x180B...0x180F, 0x200B...0x200F, 0x2028...0x202E, 0x2060...0x206F, 0x3164...0x3164,
    0xFE00...0xFE0F, 0xFEFF...0xFEFF, 0xFFA0...0xFFA0, 0xFFF0...0xFFFB, 0x110BD...0x110BD,
    0x110CD...0x110CD, 0x13430...0x1343F, 0x1BCA0...0x1BCA3, 0x1D173...0x1D17A,
    0xE0000...0xE0FFF,
  ]
}
