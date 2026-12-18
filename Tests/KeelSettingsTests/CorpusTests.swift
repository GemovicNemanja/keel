import Foundation
import KeelFixtures
import Testing

@testable import KeelSettings

// The settings cases of spec/conventions/fixtures/ (spec/conventions/README.md, Settings cases),
// one parameterised test case each.
@Suite struct CorpusTests {
  static func cases(_ group: String) throws -> [Case] {
    try spec().manifest(area: "conventions", group: group).cases
  }

  @Test(arguments: try cases("settings-combine"))
  func combines(_ item: Case) throws {
    let key = try entry(jsonText(try #require(item["entry"])))
    let groups = try (item["groups"]?.array ?? []).map(strings)
    // JSON writes a whole number without a fraction; a number key reads it as a number.
    let typed = { (json: JSONValue) throws -> SettingValue in
      switch (key.type, try settingValue(json)) {
      case (.number, .integer(let number)): .number(Double(number))
      case (_, let value): value
      }
    }
    let set = try (item["set"]?.object ?? [:]).mapValues(typed)
    let wanted = try typed(try #require(item.expected?["value"]))
    #expect(key.value(in: groups) { set[$0] } == wanted)
  }

  @Test(arguments: try cases("settings-edits"))
  func edits(_ item: Case) throws {
    let writer = SettingsWriter(
      reader: try reader(try #require(item["profile"]?.string)),
      order: try strings(item["order"]), plain: item["plain"]?.string)
    let edits = try (item["edits"]?.array ?? []).map { edit in
      SettingsEdit(
        path: try strings(edit["path"]),
        change: edit["remove"] == .bool(true)
          ? .remove : .set(try settingValue(try #require(edit["value"]))),
        block: try strings(edit["block"]),
        replaces: try edit["replaces"].map { try strings($0) })
    }
    let input = try item.inputBytes()
    let outcome = Result { () throws(SettingsEditError) in try writer.apply(edits, to: input) }
    switch (outcome, item.expected?["text"]?.string, item.expected?["refused"]?.string) {
    case (.success(let bytes), let text?, nil):
      #expect(String(decoding: bytes, as: UTF8.self) == text)
    case (.failure(let error), nil, let refused?):
      #expect(reason(error) == refused)
    default:
      Issue.record("\(outcome) does not match \(String(describing: item.expected))")
    }
  }

  @Test(arguments: try cases("settings-held"))
  func held(_ item: Case) throws {
    let writer = SettingsWriter(reader: try reader(try #require(item["profile"]?.string)))
    let paths = try (item["paths"]?.array ?? []).map(strings)
    let later = Array(try #require(item["later"]?["text"]?.string).utf8)
    let held = try writer.hold(paths, in: try item.inputBytes())
    let wanted = try (item.expected?["due"]?.array ?? []).map(strings)
    let due = try writer.due(held, in: later)
    #expect(due == wanted)
  }

  func reason(_ error: SettingsEditError) -> String {
    switch error {
    case .unreadable: "unreadable"
    case .blocked: "blocked"
    case .misread: "misread"
    }
  }
}
