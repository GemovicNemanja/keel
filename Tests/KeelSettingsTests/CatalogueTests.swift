import Foundation
import KeelFixtures
import KeelYAML
import Testing

@testable import KeelSettings

// Reading a catalogue: the schema's valid samples, the rules spec/conventions/README.md states beside
// the schema, and reading a line's value by its key's type.
@Suite struct CatalogueTests {
  /// An entry's JSON with `members` replacing the defaults of a protected strictest integer key.
  static func text(_ members: [String: String] = [:]) -> String {
    var all = [
      "key": #""limits.hours""#, "class": #""protected""#, "combine": #""strictest""#,
      "type": #"{"kind": "integer", "minimum": 0, "maximum": 720}"#, "default": "24",
      "stricter": #""lower""#, "scopes": #"["global", "agent"]"#,
      "comment": #"{"what": "What it does.", "example": "2, and when.", "why": "why so."}"#,
      "test": #""limitsHoursIsHonoured""#,
    ]
    for (name, value) in members { all[name] = value }
    let pairs = all.filter { !$0.value.isEmpty }.map { "\"\($0.key)\": \($0.value)" }
    return "{" + pairs.sorted().joined(separator: ", ") + "}"
  }

  static func catalogue(_ entries: [String]) -> Data {
    Data(#"{"formatVersion": 1, "description": "Keys.", "keys": ["#.utf8)
      + Data(entries.joined(separator: ",").utf8) + Data("]}".utf8)
  }

  static func refusal(_ entries: [String]) -> SettingsCatalogueError? {
    caught { () throws(SettingsCatalogueError) in try SettingsCatalogue(json: catalogue(entries)) }
  }

  @Test func readsEverySchemaSampleTheSchemaAccepts() throws {
    let manifest = try spec().manifest(area: "conventions", group: "settings-catalogue")
    var read = 0
    for item in manifest.cases where item.expected?["valid"] == .bool(true) {
      let json = try jsonText(try #require(item["input"]?["json"]))
      let catalogue = try SettingsCatalogue(json: Data(json.utf8))
      #expect(!catalogue.keys.isEmpty, "\(item.name)")
      read += 1
    }
    #expect(read > 0)
  }

  @Test func refusesEverySchemaSampleTheSchemaRefuses() throws {
    let manifest = try spec().manifest(area: "conventions", group: "settings-catalogue")
    var refused = 0
    for item in manifest.cases where item.expected?["valid"] == .bool(false) {
      let json = try jsonText(try #require(item["input"]?["json"]))
      #expect(
        caught { () throws(SettingsCatalogueError) in
          try SettingsCatalogue(json: Data(json.utf8))
        } != nil, "\(item.name)")
      refused += 1
    }
    #expect(refused > 0)
  }

  @Test func refusesWhatTheSchemaRefusesBeyondItsSamples() {
    let preference = [
      "class": #""preference""#, "combine": #""most_specific""#, "stricter": "",
    ]
    let named = { (members: [String: String]) in
      Self.refusal([Self.text(members)]) == SettingsCatalogueError(reason: .malformed, key: nil)
    }
    for members in [
      ["extra": "1"], ["former": "[]"],
      ["comment": #"{"what": "W.", "example": "E.", "why": "Y.", "how": "H."}"#],
      ["comment": #"{"what": "", "example": "E.", "why": "Y."}"#],
      ["type": #"{"kind": "integer", "minimum": 0, "values": ["a", "b"]}"#],
      ["type": #"{"kind": "boolean", "minimum": 0}"#, "default": "true", "stricter": "true"],
    ] {
      #expect(named(members), "\(members)")
    }
    for (members, key) in [
      (["key": #""limits..hours""#], "limits..hours"), (["key": #""1limits""#], "1limits"),
      (["key": "\"\(String(repeating: "a", count: 129))\""], String(repeating: "a", count: 129)),
      (["former": #"["Limits.hour"]"#], "limits.hours"),
      (["former": #"["a.b", "a.b"]"#], "limits.hours"),
      (["scopes": #"["global", "global"]"#], "limits.hours"),
      (["scopes": #"["Global"]"#], "limits.hours"), (["test": #""""#], "limits.hours"),
      (
        preference.merging(["type": #"{"kind": "text", "maxLength": 0}"#, "default": #""""#]) {
          $1
        }, "limits.hours"
      ),
      (
        preference.merging(["type": #"{"kind": "text", "pattern": ""}"#, "default": #""a""#]) {
          $1
        }, "limits.hours"
      ),
      (
        preference.merging([
          "type": #"{"kind": "list", "items": {"kind": "text"}, "maxItems": 0}"#,
          "default": "[]",
        ]) { $1 }, "limits.hours"
      ),
      (
        preference.merging([
          "type": #"{"kind": "enum", "values": ["a", "a"]}"#, "default": #""a""#,
        ]) { $1 }, "limits.hours"
      ),
      (
        preference.merging([
          "type": #"{"kind": "enum", "values": ["a", "B"]}"#, "default": #""a""#,
        ]) { $1 }, "limits.hours"
      ),
    ] {
      #expect(
        Self.refusal([Self.text(members)])
          == SettingsCatalogueError(reason: .malformed, key: key), "\(members)")
    }
    let file = { (text: String) in
      caught { () throws(SettingsCatalogueError) in try SettingsCatalogue(json: Data(text.utf8)) }
    }
    let entry = Self.text()
    for text in [
      #"{"formatVersion": 1, "description": "Keys.", "keys": []}"#,
      #"{"formatVersion": 1, "description": "", "keys": [\#(entry)]}"#,
      #"{"formatVersion": 1, "description": "Keys.", "keys": [\#(entry)], "more": 1}"#,
    ] {
      #expect(file(text) == SettingsCatalogueError(reason: .malformed, key: nil), "\(text)")
    }
    let schema =
      #"{"$schema": "x.json", "formatVersion": 1, "description": "K.", "keys": [\#(entry)]}"#
    #expect(file(schema) == nil)
    #expect(
      Self.refusal([Self.text(["key": #""a1_b.c""#, "former": #"["a1_b.d"]"#])]) == nil)
  }

  @Test func readsEveryMember() throws {
    let catalogue = try SettingsCatalogue(
      json: Self.catalogue([
        Self.text(["former": #"["limits.hour"]"#]),
        Self.text([
          "key": #""view.order""#, "class": #""preference""#, "combine": #""most_specific""#,
          "type":
            #"{"kind": "list", "items": {"kind": "enum", "values": ["a", "b"]}, "maxItems": 2}"#,
          "default": #"["b"]"#, "stricter": "",
        ]),
      ]))
    let key = try #require(catalogue["limits.hours"])
    #expect(catalogue.description == "Keys.")
    #expect(key.keyClass == .protected && key.combine == .strictest && key.stricter == .lower)
    #expect(key.type == .integer(minimum: 0, maximum: 720) && key.defaultValue == .integer(24))
    #expect(key.path == ["limits", "hours"] && key.takes("agent") && !key.takes("item"))
    #expect(key.former == ["limits.hour"] && key.test == "limitsHoursIsHonoured")
    #expect(
      key.comment == SettingComment(what: "What it does.", example: "2, and when.", why: "why so."))
    let order = try #require(catalogue["view.order"])
    #expect(order.type == .list(items: .enumeration(values: ["a", "b"]), maxItems: 2))
    #expect(order.defaultValue == .list(["b"]) && order.stricter == nil && order.former.isEmpty)
    #expect(catalogue["view"] == nil)
  }

  @Test func refusesAFileOfTheWrongShapeOrVersion() {
    #expect(
      caught { () throws(SettingsCatalogueError) in try SettingsCatalogue(json: Data("[".utf8)) }
        == SettingsCatalogueError(reason: .malformed, key: nil))
    let second = Data(#"{"formatVersion": 2, "description": "Keys.", "keys": []}"#.utf8)
    #expect(
      caught { () throws(SettingsCatalogueError) in try SettingsCatalogue(json: second) }
        == SettingsCatalogueError(reason: .formatVersion, key: nil))
    for members in [
      ["type": #"{"kind": "date"}"#], ["default": #""24""#], ["stricter": #""up""#],
      ["type": #"{"kind": "boolean"}"#, "default": "true"],
      ["type": #"{"kind": "list", "items": {"kind": "integer"}}"#, "default": "[]"],
      ["type": #"{"kind": "list", "items": {"kind": "text"}}"#, "default": "[]"],
    ] {
      #expect(Self.refusal([Self.text(members)])?.reason == .malformed, "\(members)")
    }
  }

  @Test func refusesADuplicateKeyAcrossFiles() throws {
    #expect(
      Self.refusal([Self.text(), Self.text()])
        == SettingsCatalogueError(reason: .duplicateKey, key: "limits.hours"))
    let one = try SettingsCatalogue(json: Self.catalogue([Self.text()]))
    #expect(
      caught { () throws(SettingsCatalogueError) in
        try SettingsCatalogue(description: "All.", keys: one.keys + one.keys)
      }?.reason == .duplicateKey)
  }

  @Test func refusesADefaultItsTypeRefuses() {
    let enumeration = #"{"kind": "enum", "values": ["a", "b"]}"#
    for members in [
      ["default": "721"],
      [
        "type": #"{"kind": "text", "maxLength": 2}"#, "default": #""abc""#, "stricter": "",
        "class": #""preference""#, "combine": #""most_specific""#,
      ],
      [
        "type": #"{"kind": "text", "pattern": "^[a-z]+$"}"#, "default": #""A""#, "stricter": "",
        "class": #""preference""#, "combine": #""most_specific""#,
      ],
      ["type": enumeration, "default": #""c""#, "stricter": #"["a", "b"]"#],
      [
        "type": #"{"kind": "list", "items": {"kind": "text"}, "maxItems": 1}"#,
        "default": #"["a", "b"]"#, "stricter": "", "class": #""preference""#,
        "combine": #""most_specific""#,
      ],
    ] {
      #expect(Self.refusal([Self.text(members)])?.reason == .defaultRefused, "\(members)")
    }
  }

  @Test func refusesAPatternThatDoesNotCompile() {
    let members = [
      "type": #"{"kind": "text", "pattern": "("}"#, "default": #""a""#, "stricter": "",
      "class": #""preference""#, "combine": #""most_specific""#,
    ]
    #expect(Self.refusal([Self.text(members)])?.reason == .patternRefused)
  }

  @Test func refusesMembersThatDoNotFitTogether() {
    let preference = [#""preference""#, #""most_specific""#]
    for members in [
      ["class": preference[0]],
      ["combine": preference[1]],
      ["class": preference[0], "combine": preference[1]],
      ["stricter": ""],
      ["type": #"{"kind": "text"}"#, "default": #""a""#, "stricter": #"["a"]"#],
      [
        "class": preference[0], "combine": #""smallest""#, "stricter": "",
        "type": #"{"kind": "text"}"#, "default": #""a""#,
      ],
      [
        "class": preference[0], "combine": #""smallest""#, "stricter": "",
        "type": #"{"kind": "boolean"}"#, "default": "true",
      ],
      ["class": #""protected""#, "combine": #""most_specific""#, "stricter": ""],
    ] {
      #expect(Self.refusal([Self.text(members)])?.reason == .ruleMismatch, "\(members)")
    }
  }

  @Test func refusesARankingThatMissesAValue() {
    let enumeration = #"{"kind": "enum", "values": ["a", "b", "c"]}"#
    for ranking in [#"["a", "b"]"#, #"["a", "b", "b"]"#, #"["a", "b", "d"]"#] {
      let members = ["type": enumeration, "default": #""a""#, "stricter": ranking]
      #expect(Self.refusal([Self.text(members)])?.reason == .rankingIncomplete, "\(ranking)")
    }
  }

  @Test func readsALineByItsType() throws {
    let integer = SettingType.integer(minimum: 1, maximum: 8)
    #expect(integer.value(of: .integer(4)) == .integer(4))
    #expect(integer.value(of: .number(4)) == .integer(4))
    for refused: YAMLValue in [.integer(9), .integer(0), .number(2.5), .string("3"), .bool(true)] {
      #expect(integer.value(of: refused) == nil, "\(refused)")
    }
    #expect(SettingType.integer(minimum: nil, maximum: nil).value(of: .number(1e300)) == nil)
    let number = SettingType.number(minimum: 0.5, maximum: 2)
    #expect(number.value(of: .integer(1)) == .number(1))
    #expect(number.value(of: .number(1.5)) == .number(1.5))
    #expect(number.value(of: .number(2.5)) == nil)
    #expect(SettingType.boolean.value(of: .bool(false)) == .boolean(false))
    #expect(SettingType.boolean.value(of: .string("true")) == nil)
    // Unicode scalars, not characters: an e with a combining accent is two.
    let text = SettingType.text(maxLength: 2, pattern: "^[^ ]*$")
    #expect(text.value(of: .string("e\u{301}")) == .text("e\u{301}"))
    #expect(text.value(of: .string("e\u{301}e")) == nil)
    #expect(text.value(of: .string("a b")) == nil)
    let words = SettingType.enumeration(values: ["all", "none"])
    #expect(words.value(of: .string("none")) == .text("none"))
    #expect(words.value(of: .string("All")) == nil)
    let list = SettingType.list(items: .text(maxLength: nil, pattern: nil), maxItems: 2)
    let lists = try ["[a]", "[]", "[a, 1]", "[a, b, c]"].map(yaml)
    #expect(lists.map(list.value(of:)) == [.list(["a"]), .list([]), nil, nil])
    #expect(list.value(of: .string("a")) == nil)
  }

  /// The value of `text` on a line of a settings file.
  func yaml(_ text: String) throws -> YAMLValue {
    let root = try reader("multi-line-with-null").read(Array("k: \(text)\n".utf8))
    guard case .mapping(let entries) = root.value, let value = entries.first?.value.value else {
      throw Unexpected("no line in \(text)")
    }
    return value
  }
}
