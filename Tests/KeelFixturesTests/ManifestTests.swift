import Foundation
import KeelFixtures
import Testing

@Suite struct ManifestTests {
  // A manifest under a disposable spec folder, for the manifests spec/ must never hold.
  static func load(_ manifest: String) throws -> Result<Manifest, FixtureError> {
    let scratch = try Scratch()
    try scratch.write("area/fixtures/group.json", manifest)
    return Result { () throws(FixtureError) in
      try SpecFolder(url: scratch.url).manifest(area: "area", group: "group")
    }
  }

  static func refusal(_ manifest: String) throws -> String? {
    guard case .failure(let error) = try load(manifest) else { return nil }
    return error.caseName
  }

  @Test func loadsAManifestAndNamesItsCases() throws {
    let manifest = try SpecFolder.keel().manifest(area: "conventions", group: "fixtures")
    #expect(!manifest.cases.isEmpty)
    #expect(manifest.cases.allSatisfy { !$0.name.isEmpty && !$0.covers.isEmpty })
    #expect(manifest.url.lastPathComponent == "fixtures.json")
    #expect(manifest.document["schema"]?.string == "../fixtures.schema.json")
    #expect(manifest.cases.map(\.description) == manifest.cases.map(\.name))
  }

  @Test func exposesTheMembersOfACase() throws {
    let manifest = try Self.load(
      #"{"formatVersion": 1, "description": "d", "cases": [{"name": "a", "covers": "b", "files": [{"text": "x"}], "expected": {"n": 1}}]}"#
    ).get()
    let item = try #require(manifest.cases.first)
    #expect(item.expected == .object(["n": .integer(1)]))
    #expect(item["files"] == .array([.object(["text": .string("x")])]))
    #expect(item["missing"] == nil)
    #expect(try item.bytes(of: #require(item["files"]?.array?.first)) == Array("x".utf8))
    #expect(try manifest.bytes(of: .object(["text": .string("y")])) == Array("y".utf8))
    #expect(thrown { try item.inputBytes() } == .noInput(path: manifest.url.path, name: "a"))
  }

  @Test func refusesAMissingManifest() throws {
    let spec = try SpecFolder.keel()
    #expect(
      thrown { try spec.manifest(area: "conventions", group: "does-not-exist") }?.caseName == "read"
    )
  }

  @Test(arguments: [
    #"{"formatVersion": 1, "description": "d", "cases": []}"#,
    #"{"formatVersion": 1, "description": "d"}"#,
    #"{"formatVersion": 1, "description": "d", "cases": {"a": 1}}"#,
  ])
  func refusesAManifestWithoutCases(_ manifest: String) throws {
    #expect(try Self.refusal(manifest) == "noCases")
  }

  @Test(arguments: [
    #"{"description": "d", "cases": [{"name": "a", "covers": "b"}]}"#,
    #"{"formatVersion": 2, "description": "d", "cases": [{"name": "a", "covers": "b"}]}"#,
    #"{"formatVersion": "1", "description": "d", "cases": [{"name": "a", "covers": "b"}]}"#,
  ])
  func refusesAnotherFormatVersion(_ manifest: String) throws {
    #expect(try Self.refusal(manifest) == "unsupportedFormatVersion")
  }

  @Test(arguments: [
    #"{"formatVersion": 1, "description": "d", "cases": [{"covers": "b"}]}"#,
    #"{"formatVersion": 1, "description": "d", "cases": [{"name": "a"}]}"#,
    #"{"formatVersion": 1, "description": "d", "cases": [{"name": 1, "covers": "b"}]}"#,
    #"{"formatVersion": 1, "description": "d", "cases": ["a"]}"#,
  ])
  func refusesACaseWithoutANameOrCovers(_ manifest: String) throws {
    #expect(try Self.refusal(manifest) == "malformedCase")
  }

  @Test func refusesTwoCasesWithOneName() throws {
    let manifest =
      #"{"formatVersion": 1, "description": "d", "cases": [{"name": "a", "covers": "b"}, {"name": "a", "covers": "c"}]}"#
    #expect(try Self.refusal(manifest) == "duplicateCaseName")
  }

  @Test func refusesAManifestThatIsNotJSON() throws {
    #expect(try Self.refusal("{") == "json")
  }

  @Test func collectsEveryFailingCase() throws {
    let manifest = try SpecFolder.keel().manifest(area: "conventions", group: "fixtures")
    let failures = caught { () throws(Failures) in
      try manifest.checkCases { item in throw Unexpected("failed \(item.name)") }
    }
    #expect(failures?.failures.count == manifest.cases.count)
    #expect(failures?.failures.first?.message == "failed \(manifest.cases[0].name)")
    let lines = failures?.description.split(separator: "\n") ?? []
    #expect(lines.first == "\(manifest.cases.count) case(s) failed:")
    #expect(lines.count == manifest.cases.count + 1)
    try manifest.checkCases { _ in }
  }

  @Test func reportsOnlyTheCasesThatFail() throws {
    let manifest = try SpecFolder.keel().manifest(area: "conventions", group: "fixtures")
    let last = try #require(manifest.cases.last).name
    let failures = caught { () throws(Failures) in
      try manifest.checkCases { item in if item.name == last { throw Unexpected("no") } }
    }
    #expect(failures?.failures.map(\.name) == [last])
  }
}
