import Foundation

/// A settings catalogue (`spec/conventions/settings-catalogue.schema.json`, format version 1): each
/// key's type, default, scopes, combine rule, class, comment and test, read and checked against the
/// rules `spec/conventions/README.md` (Settings catalogue entries) states beside the schema.
public struct SettingsCatalogue: Sendable, Equatable {
  /// What the catalogue covers.
  public let description: String
  /// The keys, in the catalogue's order.
  public let keys: [SettingsKey]

  /// Reads a catalogue file. Throws `SettingsCatalogueError` with `malformed` unless the bytes are a
  /// catalogue of the schema's shape (naming the key when one entry breaks it), `formatVersion`
  /// unless its format version is 1, and otherwise what `init(description:keys:)` throws.
  public init(json: Data) throws(SettingsCatalogueError) {
    let file: File
    do { file = try JSONDecoder().decode(File.self, from: json) } catch {
      throw SettingsCatalogueError(reason: .malformed, key: nil)
    }
    guard file.formatVersion == 1 else {
      throw SettingsCatalogueError(reason: .formatVersion, key: nil)
    }
    guard !file.description.isEmpty, !file.keys.isEmpty else {
      throw SettingsCatalogueError(reason: .malformed, key: nil)
    }
    try self.init(description: file.description, keys: file.keys)
  }

  /// A catalogue of `keys`, such as the keys of several catalogue files together. Throws
  /// `SettingsCatalogueError` naming the first key that appears twice or breaks a rule of its entry.
  public init(description: String, keys: [SettingsKey]) throws(SettingsCatalogueError) {
    var seen: Set<String> = []
    for key in keys {
      guard seen.insert(key.name).inserted else {
        throw SettingsCatalogueError(reason: .duplicateKey, key: key.name)
      }
      try key.check()
    }
    self.description = description
    self.keys = keys
  }

  /// The key named `name`, or nil.
  public subscript(name: String) -> SettingsKey? {
    keys.first { $0.name == name }
  }

  private struct File: Decodable {
    let formatVersion: Int
    let description: String
    let keys: [SettingsKey]

    private enum Member: String, CodingKey, CaseIterable {
      case schema = "$schema"
      case formatVersion, description, keys
    }

    init(from decoder: any Decoder) throws {
      try decoder.onlyMembers(Member.allCases)
      let file = try decoder.container(keyedBy: Member.self)
      _ = try file.decodeIfPresent(String.self, forKey: .schema)
      formatVersion = try file.decode(Int.self, forKey: .formatVersion)
      description = try file.decode(String.self, forKey: .description)
      keys = try file.decode([SettingsKey].self, forKey: .keys)
    }
  }
}

/// A member name of any JSON object, so that a member the schema does not allow is found.
struct AnyMember: CodingKey {
  let stringValue: String
  var intValue: Int? { nil }
  init(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}

extension Decoder {
  /// Throws a `DecodingError` when the object holds a member other than `allowed`, as the
  /// schema's `additionalProperties: false` refuses it.
  func onlyMembers(_ allowed: [some CodingKey]) throws {
    let names = Set(allowed.map(\.stringValue))
    let object = try container(keyedBy: AnyMember.self)
    if let extra = object.allKeys.first(where: { !names.contains($0.stringValue) }) {
      throw DecodingError.dataCorruptedError(
        forKey: extra, in: object, debugDescription: "a member the schema does not allow")
    }
  }
}

let lowercase = "abcdefghijklmnopqrstuvwxyz"

/// Whether `text` is a word of the schema: a scalar of `first`, then scalars of `rest`.
func isWord(
  _ text: some StringProtocol, first: String = lowercase, rest: String = lowercase + "0123456789_"
) -> Bool {
  guard let head = text.unicodeScalars.first, first.unicodeScalars.contains(head) else {
    return false
  }
  return text.unicodeScalars.allSatisfy(rest.unicodeScalars.contains)
}

/// Whether `name` is a key of the schema: dot-separated words, at most 128 characters.
func isKeyName(_ name: String) -> Bool {
  name.unicodeScalars.count <= 128
    && name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { isWord($0) }
}

/// Whether `items` holds no item twice.
func isUnique(_ items: [String]) -> Bool { Set(items).count == items.count }

/// Why a catalogue was refused, and the key it was refused at.
public struct SettingsCatalogueError: Error, Sendable, Equatable {
  /// The rule a catalogue breaks.
  public enum Reason: String, Sendable, CaseIterable {
    /// Not JSON in UTF-8, or not of the schema's shape.
    case malformed
    /// A format version other than 1.
    case formatVersion = "format_version"
    /// A key that appears twice.
    case duplicateKey = "duplicate_key"
    /// A default its own type refuses.
    case defaultRefused = "default_refused"
    /// A `pattern` that does not compile.
    case patternRefused = "pattern_refused"
    /// A class, combine rule, kind and `stricter` that the schema does not let stand together.
    case ruleMismatch = "rule_mismatch"
    /// An enum's `stricter` that does not list every value once.
    case rankingIncomplete = "ranking_incomplete"
  }

  /// The rule broken.
  public let reason: Reason
  /// The key it was broken at; nil for the file as a whole.
  public let key: String?
}

/// Whether a key applies when the file is saved, or applies at once only in its stricter direction.
public enum SettingClass: String, Sendable, Decodable {
  /// Applies when the file is saved.
  case preference
  /// A stricter value applies when the file is saved; a looser one waits for the person.
  case protected
}

/// How the values of several scopes give the value in force.
public enum CombineRule: String, Sendable, Decodable {
  /// The most specific scope's value.
  case mostSpecific = "most_specific"
  /// The smallest value.
  case smallest
  /// The strictest value, as the key's `stricter` ranks them.
  case strictest
}

/// Which values of a strictest key are stricter.
public enum Stricter: Sendable, Equatable {
  /// A boolean key: this value is the stricter.
  case boolean(Bool)
  /// A number key: lower values are stricter.
  case lower
  /// A number key: higher values are stricter.
  case higher
  /// An enum key: every value, strictest first.
  case order([String])
}

/// The comment block a settings file writes above a key.
public struct SettingComment: Sendable, Equatable, Decodable {
  /// What the key does.
  public let what: String
  /// A value someone might choose, and when.
  public let example: String
  /// Why the default is what it is.
  public let why: String
}

extension SettingComment {
  private enum Member: String, CodingKey, CaseIterable { case what, example, why }

  /// Reads a comment block of a catalogue entry. Throws a `DecodingError` for a missing or empty
  /// part, or a member the schema does not allow.
  public init(from decoder: any Decoder) throws {
    try decoder.onlyMembers(Member.allCases)
    let block = try decoder.container(keyedBy: Member.self)
    let part = { (member: Member) throws -> String in
      let text = try block.decode(String.self, forKey: member)
      guard !text.isEmpty else {
        throw DecodingError.dataCorruptedError(
          forKey: member, in: block, debugDescription: "an empty part")
      }
      return text
    }
    self.init(what: try part(.what), example: try part(.example), why: try part(.why))
  }
}

/// One key of a catalogue.
public struct SettingsKey: Sendable, Equatable, Decodable {
  /// The dotted name, such as `section.name`.
  public let name: String
  /// The key's class.
  public let keyClass: SettingClass
  /// How values from several scopes combine.
  public let combine: CombineRule
  /// The key's value type.
  public let type: SettingType
  /// The value when no scope sets one.
  public let defaultValue: SettingValue
  /// For a strictest key, which values are stricter; nil for every other key.
  public let stricter: Stricter?
  /// The scopes that may set the key, named by the consumer.
  public let scopes: [String]
  /// The comment block written above the key.
  public let comment: SettingComment
  /// The name of the test that proves code honours the key.
  public let test: String
  /// Earlier spellings a file may hold, never read as the key.
  public let former: [String]

  /// The name's words: the mapping keys from a scope's level down to the key's line.
  public var path: [String] { name.split(separator: ".").map(String.init) }

  /// Whether the key may be set in `scope`.
  public func takes(_ scope: String) -> Bool { scopes.contains(scope) }

  private enum Member: String, CodingKey, CaseIterable {
    case name = "key"
    case keyClass = "class"
    case combine, type
    case defaultValue = "default"
    case stricter
    case scopes, comment, test, former
  }

  /// Reads one entry of a catalogue file; `default` and `stricter` are read as the type's kind
  /// says. Throws a `DecodingError` for an entry not of the schema's shape.
  public init(from decoder: any Decoder) throws {
    try decoder.onlyMembers(Member.allCases)
    let entry = try decoder.container(keyedBy: Member.self)
    name = try entry.decode(String.self, forKey: .name)
    keyClass = try entry.decode(SettingClass.self, forKey: .keyClass)
    combine = try entry.decode(CombineRule.self, forKey: .combine)
    type = try entry.decode(SettingType.self, forKey: .type)
    scopes = try entry.decode([String].self, forKey: .scopes)
    comment = try entry.decode(SettingComment.self, forKey: .comment)
    test = try entry.decode(String.self, forKey: .test)
    former = try entry.decodeIfPresent([String].self, forKey: .former) ?? []
    guard !entry.contains(.former) || !former.isEmpty else {
      throw DecodingError.dataCorruptedError(
        forKey: .former, in: entry, debugDescription: "an empty list of former spellings")
    }
    switch type {
    case .boolean:
      defaultValue = .boolean(try entry.decode(Bool.self, forKey: .defaultValue))
      stricter = try entry.decodeIfPresent(Bool.self, forKey: .stricter).map { .boolean($0) }
    case .integer, .number:
      defaultValue =
        if case .integer = type {
          .integer(try entry.decode(Int.self, forKey: .defaultValue))
        } else {
          .number(try entry.decode(Double.self, forKey: .defaultValue))
        }
      stricter = try entry.decodeIfPresent(String.self, forKey: .stricter).map { word in
        guard word == "lower" || word == "higher" else {
          throw DecodingError.dataCorruptedError(
            forKey: .stricter, in: entry, debugDescription: "lower or higher")
        }
        return word == "lower" ? .lower : .higher
      }
    case .text, .enumeration:
      defaultValue = .text(try entry.decode(String.self, forKey: .defaultValue))
      stricter = try entry.decodeIfPresent([String].self, forKey: .stricter).map { .order($0) }
    case .list:
      defaultValue = .list(try entry.decode([String].self, forKey: .defaultValue))
      stricter = nil
      guard !entry.contains(.stricter) else {
        throw DecodingError.dataCorruptedError(
          forKey: .stricter, in: entry, debugDescription: "a list has no stricter")
      }
    }
  }

  /// Checks the rules of `spec/conventions/README.md` and the schema's rules between members.
  func check() throws(SettingsCatalogueError) {
    let fail = { (reason: SettingsCatalogueError.Reason) in
      SettingsCatalogueError(reason: reason, key: name)
    }
    let shaped =
      isKeyName(name) && former.allSatisfy(isKeyName) && isUnique(former) && !scopes.isEmpty
      && scopes.allSatisfy { isWord($0) } && isUnique(scopes) && !test.isEmpty
      && type.isShaped
    guard shaped else { throw fail(.malformed) }
    guard type.patternsCompile else { throw fail(.patternRefused) }
    guard type.admits(defaultValue) else { throw fail(.defaultRefused) }
    switch (combine, keyClass, stricter, type) {
    case (.strictest, .protected, .boolean?, .boolean), (.strictest, .protected, .lower?, .integer),
      (.strictest, .protected, .lower?, .number), (.strictest, .protected, .higher?, .integer),
      (.strictest, .protected, .higher?, .number), (.smallest, .preference, .none, .integer),
      (.smallest, .preference, .none, .number), (.mostSpecific, .preference, .none, _):
      break
    case (.strictest, .protected, .order(let ranked)?, .enumeration(let values)):
      guard ranked.count == values.count, Set(ranked) == Set(values) else {
        throw fail(.rankingIncomplete)
      }
    default: throw fail(.ruleMismatch)
    }
  }
}
