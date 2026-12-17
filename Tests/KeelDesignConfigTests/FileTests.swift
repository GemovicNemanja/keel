import Foundation
import Testing

@testable import KeelDesignConfig

// The four refusals that reject a whole file (spec/design/README.md section 6), and their
// diagnostics.
@Suite struct FileTests {
  @Test func unreadableFile() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-design-\(UUID().uuidString)", isDirectory: true)
    let error = refusal { () throws(DesignFileError) in
      try DesignConfiguration(contentsOf: folder.appendingPathComponent("absent.json"))
    }
    #expect(error == .unreadable)
    #expect(line(DesignFileError.unreadable.diagnostic) == "error file_unreadable  -")
  }

  @Test func readsAFileFromDisk() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-design-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("design.json")
    try Data(#"{"formatVersion": 1, "radius": {"md": 9}}"#.utf8).write(to: file)
    let (design, diagnostics) = DesignResolver.resolve(try DesignConfiguration(contentsOf: file))
    #expect(diagnostics.isEmpty)
    #expect(design.tokens(.light).radius.md == 9)
  }

  @Test(
    arguments: [
      [0xFF, 0xFE, 0x7B, 0x7D],
      Array("not json".utf8),
      Array("[1, 2]".utf8),
      Array("\"text\"".utf8),
      Array("{\"formatVersion\": 1".utf8),
    ] as [[UInt8]])
  func refusesWhatIsNotOneJSONObjectInUTF8(_ bytes: [UInt8]) {
    let error = refusal { () throws(DesignFileError) in try DesignConfiguration(data: Data(bytes)) }
    #expect(error == .jsonInvalid)
    #expect(error.map { line($0.diagnostic) } == "error json_invalid  -")
  }

  @Test func refusesAMissingFormatVersion() {
    let error = refusal { () throws(DesignFileError) in try configuration(#"{"color": {}}"#) }
    #expect(error == .formatVersionMissing)
    #expect(
      error.map { line($0.diagnostic) } == "error format_version_missing formatVersion -")
  }

  @Test(arguments: [#"2"#, #"0"#, #""1""#, #"1.5"#, #"null"#])
  func refusesAnUnsupportedFormatVersion(_ version: String) {
    let error = refusal { () throws(DesignFileError) in
      try configuration(#"{"formatVersion": "# + version + "}")
    }
    #expect(error == .formatVersionUnsupported)
    #expect(
      error.map { line($0.diagnostic) } == "error format_version_unsupported formatVersion -")
  }

  @Test func acceptsFormatVersionOneWrittenWithAFraction() throws {
    #expect(try configuration(#"{"formatVersion": 1.0}"#).root["formatVersion"] == .number(1))
  }
}
