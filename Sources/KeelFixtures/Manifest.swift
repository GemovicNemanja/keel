import Foundation

/// One fixture manifest (`spec/conventions/README.md`, Fixture manifests): a group of cases, each
/// with its input and its expected outcome, and the folder its stored files are read from.
public struct Manifest: Sendable {
  /// The manifest file.
  public let url: URL
  /// The whole manifest, for members beside `cases`.
  public let document: JSONValue
  /// Every case, in manifest order. Never empty.
  public let cases: [Case]
  let inputs: Inputs

  init(url: URL) throws(FixtureError) {
    let path = url.path
    let document = try JSONValue(parsing: try SpecFolder.read(url), path: path)
    guard document["formatVersion"] == .integer(1) else {
      throw .unsupportedFormatVersion(path: path)
    }
    guard let raw = document["cases"]?.array, !raw.isEmpty else { throw .noCases(path: path) }
    let inputs = Inputs(folder: url.deletingLastPathComponent())
    var names = Set<String>()
    var cases: [Case] = []
    for (index, value) in raw.enumerated() {
      guard let name = value["name"]?.string, let covers = value["covers"]?.string else {
        throw .malformedCase(path: path, index: index)
      }
      guard names.insert(name).inserted else {
        throw .duplicateCaseName(path: path, name: name)
      }
      cases.append(Case(name: name, covers: covers, value: value, manifest: path, inputs: inputs))
    }
    self.url = url
    self.document = document
    self.cases = cases
    self.inputs = inputs
  }

  /// Builds the bytes of an input in any form, for inputs a manifest keeps beside its cases.
  /// Throws when the input is malformed, a stored file is missing, an edit does not occur exactly
  /// once or a generated input's digest does not hold.
  public func bytes(of input: JSONValue) throws(FixtureError) -> [UInt8] {
    try inputs.bytes(of: input)
  }

  /// Runs `check` on every case and collects every failure instead of stopping at the first.
  /// Throws `Failures` naming each case whose check threw, with what it threw.
  public func checkCases(_ check: (Case) throws -> Void) throws(Failures) {
    var failures: [Failures.Failure] = []
    for item in cases {
      do {
        try check(item)
      } catch {
        failures.append(Failures.Failure(name: item.name, message: String(describing: error)))
      }
    }
    if !failures.isEmpty { throw Failures(failures: failures) }
  }
}

/// One case of a manifest. Its description is its name, so a parameterised test names the case.
public struct Case: Sendable, CustomStringConvertible {
  /// The case's name, unique in its manifest.
  public let name: String
  /// The rule or code the case proves.
  public let covers: String
  let value: JSONValue
  let manifest: String
  let inputs: Inputs

  /// The case's name.
  public var description: String { name }

  /// The case's `expected` member, or nil when it has none.
  public var expected: JSONValue? { value["expected"] }

  /// A member of the case object, such as one an area defines, or nil when it has none.
  public subscript(member: String) -> JSONValue? { value[member] }

  /// The bytes of the case's `input`. Throws `FixtureError.noInput` when the case has none, and
  /// `FixtureError.inCase`, naming the case, when the input cannot be built.
  public func inputBytes() throws(FixtureError) -> [UInt8] {
    guard let input = value["input"] else { throw .noInput(path: manifest, name: name) }
    return try bytes(of: input)
  }

  /// The bytes of an input the case holds under a member of its area's own. Throws
  /// `FixtureError.inCase`, naming the case, when the input cannot be built.
  public func bytes(of input: JSONValue) throws(FixtureError) -> [UInt8] {
    do {
      return try inputs.bytes(of: input)
    } catch {
      throw .inCase(name: name, error)
    }
  }
}

// Builds input bytes from the five forms of spec/conventions/fixtures.schema.json, reading stored
// files from the manifest's folder.
struct Inputs: Sendable {
  let folder: URL

  func bytes(of input: JSONValue, part: Bool = false) throws(FixtureError) -> [UInt8] {
    guard let members = input.object else { throw .unknownInputForm(input) }
    switch Set(members.keys) {
    case ["text"]:
      guard let text = members["text"]?.string else { break }
      return Array(text.utf8)
    case ["json"] where !part:
      guard let json = members["json"] else { break }
      return Array(json.compactText.utf8)
    case ["file"]:
      guard let file = members["file"]?.string else { break }
      return try stored(file)
    case ["base", "edits"]:
      guard let base = members["base"]?.string, let edits = members["edits"]?.array,
        !edits.isEmpty
      else { break }
      return try apply(edits, to: base, input: input)
    case ["generate"] where !part:
      guard let generate = members["generate"] else { break }
      return try self.generate(generate, input: input)
    default: break
    }
    throw .unknownInputForm(input)
  }

  private func stored(_ relative: String) throws(FixtureError) -> [UInt8] {
    // The schema's stored-path pattern: each name of letters, digits, ".", "_" and "-", never
    // starting with ".", so no name climbs out of files/ or reaches a hidden file.
    let segments = relative.split(separator: "/", omittingEmptySubsequences: false)
    guard segments.count > 1, segments[0] == "files",
      segments.allSatisfy({
        !$0.isEmpty && !$0.hasPrefix(".") && $0.utf8.allSatisfy(Self.named.contains)
      })
    else { throw .storedPathOutsideFiles(relative) }
    return try SpecFolder.read(folder.appendingPathComponent(relative))
  }

  private func apply(_ edits: [JSONValue], to base: String, input: JSONValue)
    throws(FixtureError) -> [UInt8]
  {
    var bytes = try stored(base)
    guard String(validating: bytes, as: UTF8.self) != nil else { throw .editOnBinary(path: base) }
    // A UTF-8 needle can only match at a character boundary, so byte edits keep the text UTF-8.
    for edit in edits {
      guard let replace = edit["replace"]?.string, let with = edit["with"]?.string,
        edit.object?.count == 2, !replace.isEmpty
      else { throw .unknownInputForm(input) }
      let found = Self.ranges(of: Array(replace.utf8), in: bytes)
      guard found.count == 1, let at = found.first else {
        throw .editNotUnique(replace: replace, occurrences: found.count)
      }
      bytes.replaceSubrange(at..<(at + replace.utf8.count), with: Array(with.utf8))
    }
    return bytes
  }

  private func generate(_ spec: JSONValue, input: JSONValue) throws(FixtureError) -> [UInt8] {
    guard let members = spec.object,
      Set(members.keys).isSubset(of: ["prefix", "repeat", "suffix", "length", "sha256"]),
      let pattern = members["repeat"]?.string.map({ Array($0.utf8) }), !pattern.isEmpty,
      pattern.allSatisfy({ $0 < 0x80 }),
      let length = members["length"]?.integer, length >= 0,
      let digest = members["sha256"]?.string
    else { throw .unknownInputForm(input) }
    var prefix: [UInt8] = []
    var suffix: [UInt8] = []
    if let part = members["prefix"] { prefix = try bytes(of: part, part: true) }
    if let part = members["suffix"] { suffix = try bytes(of: part, part: true) }
    let fixed = prefix.count + suffix.count
    guard length >= fixed else { throw .generateTooShort(length: length, fixed: fixed) }
    var out = prefix
    out.reserveCapacity(length)
    for offset in 0..<(length - fixed) { out.append(pattern[offset % pattern.count]) }
    out += suffix
    let actual = SHA256.hex(out)
    guard actual == digest else { throw .digestMismatch(expected: digest, actual: actual) }
    return out
  }

  private static let named = Set(
    "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-".utf8)

  // The byte offsets where `needle` starts in `haystack`, overlapping matches included, so text
  // that occurs twice in an overlapping way is not mistaken for text that occurs once.
  private static func ranges(of needle: [UInt8], in haystack: [UInt8]) -> [Int] {
    guard needle.count <= haystack.count else { return [] }
    return (0...(haystack.count - needle.count)).filter {
      haystack[$0..<($0 + needle.count)].elementsEqual(needle)
    }
  }
}
