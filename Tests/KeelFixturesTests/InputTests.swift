import Foundation
import KeelFixtures
import Testing

// The input rules a corpus cannot state: forms that are not exactly one form, stored paths outside
// files/, and how a refusal names its case. The input cases themselves are in CorpusTests.
@Suite struct InputTests {
  // Runs `body` on a manifest with one case and the given stored files, under a disposable spec
  // folder that lasts until `body` returns.
  static func withManifest(files: [String: String] = [:], _ body: (Manifest) throws -> Void) throws
  {
    let scratch = try Scratch()
    try scratch.write(
      "area/fixtures/group.json",
      #"{"formatVersion": 1, "description": "d", "cases": [{"name": "only", "covers": "c"}]}"#)
    for (path, text) in files { try scratch.write("area/fixtures/\(path)", text) }
    try withExtendedLifetime(scratch) {
      try body(try SpecFolder(url: scratch.url).manifest(area: "area", group: "group"))
    }
  }

  static func input(_ json: String) throws -> JSONValue {
    try JSONValue(parsing: Array(json.utf8), path: "test")
  }

  @Test func serializesAJSONInputCompactlyWithSortedMembers() throws {
    try Self.withManifest { manifest in
      let input = try Self.input(#"{"json": {"b": 1, "a": [true, null, 2.5], "é": "x\ny"}}"#)
      let expected = #"{"a":[true,null,2.5],"b":1,"é":"x\ny"}"#
      #expect(try manifest.bytes(of: input) == Array(expected.utf8))
    }
  }

  @Test(arguments: [
    #"{"bytes": "x"}"#,
    #"{"text": "x", "file": "files/a.txt"}"#,
    #"{"text": 1}"#,
    #"{"base": "files/a.txt"}"#,
    #"{"base": "files/a.txt", "edits": []}"#,
    #"{"base": "files/a.txt", "edits": [{"replace": "", "with": "y"}]}"#,
    #"{"base": "files/a.txt", "edits": [{"replace": "a", "with": "y", "also": 1}]}"#,
    #"{"generate": {"repeat": "", "length": 1, "sha256": ""}}"#,
    #"{"generate": {"repeat": "x", "length": -1, "sha256": ""}}"#,
    #"{"generate": {"repeat": "é", "length": 1, "sha256": ""}}"#,
    #"{"generate": {"repeat": "x", "sha256": ""}}"#,
    #"{"generate": {"repeat": "x", "length": 1, "sha256": "", "extra": 1}}"#,
    #"{"generate": {"prefix": {"json": 1}, "repeat": "x", "length": 1, "sha256": ""}}"#,
    #"{"generate": {"suffix": {"generate": {}}, "repeat": "x", "length": 1, "sha256": ""}}"#,
    #"[]"#,
  ])
  func refusesAnythingButExactlyOneForm(_ json: String) throws {
    try Self.withManifest(files: ["files/a.txt": "a"]) { manifest in
      #expect(thrown { try manifest.bytes(of: Self.input(json)) }?.caseName == "unknownInputForm")
    }
  }

  @Test(arguments: [
    "a.txt", "files/../a.txt", "files/.hidden", "files//a.txt", "files/", "other/a.txt",
    "files/a b.txt", "files/é.txt", "files/a\\b.txt",
  ])
  func refusesAStoredPathOutsideFiles(_ path: String) throws {
    try Self.withManifest(files: ["a.txt": "a", "files/.hidden": "h", "files/a b.txt": "s"]) {
      manifest in
      let input = JSONValue.object(["file": .string(path)])
      #expect(thrown { try manifest.bytes(of: input) } == .storedPathOutsideFiles(path))
    }
  }

  @Test func countsOverlappingOccurrencesOfAnEdit() throws {
    try Self.withManifest(files: ["files/a.txt": "aaa"]) { manifest in
      let input = try Self.input(
        #"{"base": "files/a.txt", "edits": [{"replace": "aa", "with": "b"}]}"#)
      #expect(
        thrown { try manifest.bytes(of: input) } == .editNotUnique(replace: "aa", occurrences: 2))
    }
  }

  @Test func readsAStoredPathOfEveryAllowedCharacter() throws {
    try Self.withManifest(files: ["files/Az09/a_b-c.d.txt": "ok"]) { manifest in
      let input = JSONValue.object(["file": .string("files/Az09/a_b-c.d.txt")])
      let bytes = try manifest.bytes(of: input)
      #expect(bytes == Array("ok".utf8))
    }
  }

  @Test func refusesAnEditLongerThanItsText() throws {
    try Self.withManifest(files: ["files/a.txt": "ab"]) { manifest in
      let input = try Self.input(
        #"{"base": "files/a.txt", "edits": [{"replace": "abc", "with": "x"}]}"#)
      #expect(
        thrown { try manifest.bytes(of: input) } == .editNotUnique(replace: "abc", occurrences: 0))
    }
  }

  @Test func reportsTheOccurrencesOfAnEdit() throws {
    try Self.withManifest(files: ["files/a.txt": "x, x, x"]) { manifest in
      let input = try Self.input(
        #"{"base": "files/a.txt", "edits": [{"replace": "x", "with": "y"}]}"#)
      #expect(
        thrown { try manifest.bytes(of: input) } == .editNotUnique(replace: "x", occurrences: 3))
    }
  }

  @Test func namesTheCaseWhoseInputIsRefused() throws {
    let spec = try SpecFolder.keel()
    let manifest = try spec.manifest(area: "conventions", group: "inputs")
    let item = try #require(manifest.cases.first { $0.name == "generate-digest-mismatch" })
    let error = try #require(thrown { try item.inputBytes() })
    guard case .inCase(let name, let cause) = error else { throw Unexpected("\(error)") }
    #expect(name == "generate-digest-mismatch")
    #expect(cause.caseName == "digestMismatch")
    #expect(
      error.description.hasPrefix("case generate-digest-mismatch: generated input hashes to "))
  }

  @Test func refusesAGeneratedInputShorterThanItsParts() throws {
    try Self.withManifest { manifest in
      let input = try Self.input(
        #"{"generate": {"prefix": {"text": "abc"}, "repeat": "b", "suffix": {"text": "c"}, "length": 2, "sha256": ""}}"#
      )
      #expect(thrown { try manifest.bytes(of: input) } == .generateTooShort(length: 2, fixed: 4))
    }
  }

  @Test func describesEveryRefusal() {
    let errors: [FixtureError] = [
      .specFolderNotFound(from: "/x"), .read(path: "p", reason: "r"), .json(path: "p", reason: "r"),
      .unsupportedFormatVersion(path: "p"), .noCases(path: "p"),
      .malformedCase(path: "p", index: 0),
      .duplicateCaseName(path: "p", name: "n"), .noInput(path: "p", name: "n"),
      .unknownInputForm(.null), .storedPathOutsideFiles("x"),
      .editNotUnique(replace: "r", occurrences: 0), .editOnBinary(path: "p"),
      .generateTooShort(length: 1, fixed: 2), .digestMismatch(expected: "e", actual: "a"),
      .pointer("/x"), .inCase(name: "n", .pointer("/x")),
    ]
    let descriptions = errors.map(\.description)
    #expect(Set(descriptions).count == errors.count)
    #expect(descriptions.allSatisfy { !$0.isEmpty })
  }
}
