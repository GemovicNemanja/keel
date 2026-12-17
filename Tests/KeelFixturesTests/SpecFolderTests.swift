import Foundation
import KeelFixtures
import Testing

@Suite struct SpecFolderTests {
  @Test func findsKeelsOwnSpecFolder() throws {
    let keel = try SpecFolder.keel()
    #expect(keel.url.lastPathComponent == "spec")
    #expect(try keel.text("README.md").hasPrefix("# Specifications"))
  }

  @Test func findsTheSpecFolderEnclosingTheCallersFile() throws {
    #expect(
      try SpecFolder.enclosing().url.standardizedFileURL
        == SpecFolder.keel().url.standardizedFileURL)
  }

  @Test func findsTheNearestEnclosingSpecFolder() throws {
    let scratch = try Scratch()
    try scratch.write("spec/README.md", "outer")
    try scratch.write("inner/spec/README.md", "inner")
    let file = scratch.url.appendingPathComponent("inner/Tests/Some/File.swift").path
    #expect(try SpecFolder.enclosing(file).text("README.md") == "inner")
  }

  @Test func refusesWhenNoSpecFolderEncloses() throws {
    let scratch = try Scratch()
    let file = scratch.url.appendingPathComponent("a/b.swift").path
    #expect(thrown { try SpecFolder.enclosing(file) } == .specFolderNotFound(from: file))
  }

  @Test func readsBytesTextAndJSON() throws {
    let scratch = try Scratch()
    try scratch.write("area/doc.json", #"{"a": [1, 2.5, "x", null, true]}"#)
    try scratch.write("area/bytes.bin", [0xFF, 0x00])
    let spec = SpecFolder(url: scratch.url)
    #expect(try spec.bytes("area/bytes.bin") == [0xFF, 0x00])
    #expect(try spec.text("area/doc.json").hasPrefix("{"))
    let expected: JSONValue = .object([
      "a": .array([.integer(1), .number(2.5), .string("x"), .null, .bool(true)])
    ])
    #expect(try spec.json("area/doc.json") == expected)
    #expect(spec.path("area/doc.json") == scratch.url.appendingPathComponent("area/doc.json"))
  }

  @Test func refusesUnreadableAndMalformedFiles() throws {
    let scratch = try Scratch()
    try scratch.write("bad.json", "{")
    try scratch.write("binary.txt", [0xFF])
    let spec = SpecFolder(url: scratch.url)
    #expect(thrown { try spec.bytes("missing") }?.caseName == "read")
    #expect(thrown { try spec.json("bad.json") }?.caseName == "json")
    #expect(thrown { try spec.text("binary.txt") }?.caseName == "read")
  }
}
