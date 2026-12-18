import KeelJSONSchema
import Testing

@testable import KeelMCP

// What the guidance transcripts leave to the guidance itself: the caps and the ids it is refused
// for when it is made, how bytes are counted, and the sections a document carries.
@Suite struct GuidanceTests {
  static func section(_ id: String, text: String = "Text.", cap: Int = 1024) -> MCPGuidanceSection {
    MCPGuidanceSection(id: id, title: "T", text: text, cap: cap)
  }

  static func guidance(
    _ sections: [MCPGuidanceSection], orientation: String = "O", orientationCap: Int = 64,
    documentCap: Int = 4096
  ) throws(MCPGuidanceError) -> MCPGuidance {
    try MCPGuidance(
      orientation: orientation, orientationCap: orientationCap, sections: sections,
      documentCap: documentCap)
  }

  // {"id":"a","text":"","title":"T"} is 32 bytes; the text adds its escaped length.
  static let escaped = "\"\\\n\u{1}\u{E9}/"
  static let escapedBytes = 47

  @Test func anOverCapSectionFailsItsBoundTest() throws {
    let at = try Self.guidance([Self.section("a", text: Self.escaped, cap: Self.escapedBytes)])
    let contents = try at.document(sections: [])["contents"]
    #expect(
      contents
        == .array([
          .object([
            "id": .string("a"), "title": .string("T"), "bytes": .integer(Self.escapedBytes),
          ])
        ]))
    #expect(throws: MCPGuidanceError.sectionOverCap(id: "a", bytes: 47, cap: 46)) {
      try Self.guidance([Self.section("a", text: Self.escaped, cap: Self.escapedBytes - 1)])
    }
  }

  @Test func theOrientationIsCappedInUTF8Bytes() throws {
    let orientation = String(repeating: "\u{E9}", count: 4)
    let made = try Self.guidance([], orientation: orientation, orientationCap: 8)
    #expect(made.orientation == orientation)
    #expect(throws: MCPGuidanceError.orientationOverCap(bytes: 8, cap: 7)) {
      try Self.guidance([], orientation: orientation, orientationCap: 7)
    }
  }

  @Test func theDocumentWithEverySectionIsCapped() throws {
    let sections = [Self.section("a"), Self.section("b")]
    let made = try Self.guidance(sections)
    let whole = MCPStdio.encode(.object(try made.document(sections: ["a", "b"]))).count
    _ = try Self.guidance(sections, documentCap: whole)
    #expect(throws: MCPGuidanceError.documentOverCap(bytes: whole, cap: whole - 1)) {
      try Self.guidance(sections, documentCap: whole - 1)
    }
  }

  @Test func sectionIdsAreDottedLowercaseWordsAndUnique() throws {
    for id in ["", "Workflow", "1a", "a..b", "a.", ".a", "a-b", "a b", "_a", "a.1b"] {
      #expect(throws: MCPGuidanceError.sectionIdInvalid(id)) {
        try Self.guidance([Self.section(id)])
      }
    }
    let made = try Self.guidance([Self.section("a"), Self.section("a_1.b2"), Self.section("z9")])
    #expect(made.sections.map(\.id) == ["a", "a_1.b2", "z9"])
    #expect(throws: MCPGuidanceError.sectionRepeated("a")) {
      try Self.guidance([Self.section("a"), Self.section("b"), Self.section("a")])
    }
  }

  @Test func aDocumentCarriesWhatWasAskedInTheSectionsOrder() throws {
    let made = try Self.guidance([Self.section("a"), Self.section("b"), Self.section("c")])
    let ids = { (asked: [String]) throws -> [String] in
      try made.document(sections: asked)["sections"]?.array?.compactMap { $0["id"]?.string } ?? []
    }
    let none = try ids([])
    let some = try ids(["c", "a", "c"])
    #expect(none == [])
    #expect(some == ["a", "c"])
    let document = try made.document(sections: ["b"])
    #expect(document.keys.sorted() == ["contents", "orientation", "sections"])
    #expect(document["orientation"] == .string("O"))
    #expect(
      document["sections"]
        == .array([.object(["id": .string("b"), "title": .string("T"), "text": .string("Text.")])]))
  }

  @Test func unknownIdsAreNamedOnceInTheOrderGiven() throws {
    let made = try Self.guidance([Self.section("a")])
    #expect(throws: MCPGuidanceError.sectionsUnknown(["z", "A", "a.b"])) {
      try made.document(sections: ["z", "a", "A", "z", "a.b"])
    }
  }

  @Test func idsAreComparedByteForByte() throws {
    let made = try Self.guidance([Self.section("a")])
    // Canonically equivalent, so equal as Swift strings, but different bytes.
    #expect(throws: MCPGuidanceError.sectionsUnknown(["\u{E9}", "e\u{301}"])) {
      try made.document(sections: ["\u{E9}", "a", "e\u{301}", "\u{E9}"])
    }
  }

  @Test func aLongRequestNamesEachUnknownIdOnce() throws {
    let made = try Self.guidance([Self.section("a")])
    let ids = (0..<20_000).map { "x\($0)" }
    #expect(throws: MCPGuidanceError.sectionsUnknown(ids)) {
      try made.document(sections: ids + ids + ["a"])
    }
  }
}
