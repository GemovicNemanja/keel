import Foundation
import KeelYAML

/// One value of a key, as its type reads it. An enum's value is a text.
public enum SettingValue: Sendable, Equatable {
  /// A boolean.
  case boolean(Bool)
  /// A whole number.
  case integer(Int)
  /// A number.
  case number(Double)
  /// A text or an enum's value.
  case text(String)
  /// A list of texts.
  case list([String])

  /// Whether a YAML value is this value, compared by kind: an integer and a number are equal when
  /// their values are, and texts by their Unicode scalars.
  func holds(_ yaml: YAMLValue) -> Bool {
    switch (self, yaml) {
    case (.boolean(let value), .bool(let other)): value == other
    case (.integer(let value), .integer(let other)): value == other
    case (.integer(let value), .number(let other)), (.number(let other), .integer(let value)):
      Double(value) == other
    case (.number(let value), .number(let other)): value == other
    case (.text(let value), .string(let other)):
      value.unicodeScalars.elementsEqual(other.unicodeScalars)
    case (.list(let items), .sequence(let nodes)):
      items.count == nodes.count && zip(items, nodes).allSatisfy { Self.text($0).holds($1.value) }
    default: false
    }
  }
}

/// A key's value type, by kind, with its bounds (`spec/conventions/settings-catalogue.schema.json`).
public indirect enum SettingType: Sendable, Equatable, Decodable {
  /// `true` or `false`.
  case boolean
  /// A whole number within the bounds given.
  case integer(minimum: Double?, maximum: Double?)
  /// A finite number within the bounds given.
  case number(minimum: Double?, maximum: Double?)
  /// A text of at most `maxLength` Unicode scalars in which `pattern` is found.
  case text(maxLength: Int?, pattern: String?)
  /// One of `values`.
  case enumeration(values: [String])
  /// At most `maxItems` texts, each of the type `items`, a text or an enum.
  case list(items: SettingType, maxItems: Int?)

  private enum Member: String, CodingKey {
    case kind, minimum, maximum, maxLength, pattern, values, items, maxItems
  }

  /// Reads a type object of a catalogue entry. Throws a `DecodingError` for an unknown kind, a
  /// member of the wrong shape, or a member its kind does not take.
  public init(from decoder: any Decoder) throws {
    let type = try decoder.container(keyedBy: Member.self)
    let bound = { (member: Member) in try type.decodeIfPresent(Double.self, forKey: member) }
    let kind = try type.decode(String.self, forKey: .kind)
    let taken: [String: [Member]] = [
      "boolean": [], "integer": [.minimum, .maximum], "number": [.minimum, .maximum],
      "text": [.maxLength, .pattern], "enum": [.values], "list": [.items, .maxItems],
    ]
    try decoder.onlyMembers([.kind] + (taken[kind] ?? []))
    switch kind {
    case "boolean": self = .boolean
    case "integer": self = .integer(minimum: try bound(.minimum), maximum: try bound(.maximum))
    case "number": self = .number(minimum: try bound(.minimum), maximum: try bound(.maximum))
    case "text":
      self = .text(
        maxLength: try type.decodeIfPresent(Int.self, forKey: .maxLength),
        pattern: try type.decodeIfPresent(String.self, forKey: .pattern))
    case "enum": self = .enumeration(values: try type.decode([String].self, forKey: .values))
    case "list":
      let items = try type.decode(SettingType.self, forKey: .items)
      switch items {
      case .text, .enumeration:
        self = .list(items: items, maxItems: try type.decodeIfPresent(Int.self, forKey: .maxItems))
      default:
        throw DecodingError.dataCorruptedError(
          forKey: .items, in: type, debugDescription: "a list holds texts or enum values")
      }
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .kind, in: type, debugDescription: "an unknown kind")
    }
  }

  /// Whether the type admits `value`: its kind, within its bounds.
  public func admits(_ value: SettingValue) -> Bool {
    let within = { (number: Double, minimum: Double?, maximum: Double?) in
      number >= (minimum ?? -.infinity) && number <= (maximum ?? .infinity)
    }
    switch (self, value) {
    case (.boolean, .boolean): return true
    case (.integer(let minimum, let maximum), .integer(let number)):
      return within(Double(number), minimum, maximum)
    case (.number(let minimum, let maximum), .number(let number)):
      return number.isFinite && within(number, minimum, maximum)
    case (.text(let maxLength, let pattern), .text(let text)):
      return text.unicodeScalars.count <= maxLength ?? .max
        && pattern.map { found($0, in: text) } ?? true
    case (.enumeration(let values), .text(let text)): return values.contains(text)
    case (.list(let item, let maxItems), .list(let items)):
      return items.count <= maxItems ?? .max && items.allSatisfy { item.admits(.text($0)) }
    default: return false
    }
  }

  /// The value a YAML value is for this type, or nil when the type refuses it: a boolean for
  /// `boolean`; an integer, or a number with no fraction, for `integer`; an integer or a number for
  /// `number`; a string for `text` and `enum`; a sequence of strings for `list`; each admitted.
  public func value(of yaml: YAMLValue) -> SettingValue? {
    let value: SettingValue? =
      switch (self, yaml) {
      case (.boolean, .bool(let flag)): .boolean(flag)
      case (.integer, .integer(let number)): .integer(number)
      case (.integer, .number(let number)) where number.rounded() == number && abs(number) < 0x1p53:
        .integer(Int(number))
      case (.number, .integer(let number)): .number(Double(number))
      case (.number, .number(let number)): .number(number)
      case (.text, .string(let text)), (.enumeration, .string(let text)): .text(text)
      case (.list, .sequence(let nodes)):
        Self.texts(nodes).map { .list($0) }
      default: nil
      }
    return value.flatMap { admits($0) ? $0 : nil }
  }

  /// The strings of a sequence, or nil when an item is no string.
  private static func texts(_ nodes: [YAMLNode]) -> [String]? {
    let texts = nodes.compactMap { node -> String? in
      if case .string(let text) = node.value { text } else { nil }
    }
    return texts.count == nodes.count ? texts : nil
  }

  /// Whether the type's members hold what the schema allows: an enum's values are two or more
  /// distinct lowercase words, and a length, a count and a pattern are not empty.
  var isShaped: Bool {
    switch self {
    case .text(let maxLength, let pattern):
      return maxLength.map { $0 >= 1 } ?? true && pattern.map { !$0.isEmpty } ?? true
    case .enumeration(let values):
      let word = { (value: String) in
        isWord(value, first: lowercase + "0123456789", rest: lowercase + "0123456789_-")
      }
      return values.count >= 2 && isUnique(values) && values.allSatisfy(word)
    case .list(let item, let maxItems): return maxItems.map { $0 >= 1 } ?? true && item.isShaped
    case .boolean, .integer, .number: return true
    }
  }

  /// Whether every pattern the type holds compiles.
  var patternsCompile: Bool {
    switch self {
    case .text(_, let pattern?): (try? NSRegularExpression(pattern: pattern)) != nil
    case .list(let item, _): item.patternsCompile
    default: true
    }
  }
}

/// Whether `pattern` is found anywhere in `text`, as a JSON Schema `pattern` is; a pattern that
/// does not compile is found nowhere.
func found(_ pattern: String, in text: String) -> Bool {
  guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
  return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
}

extension SettingsKey {
  /// The value in force over scope groups (`spec/conventions/README.md`, Scope groups). Each group
  /// lists scopes most specific first, and the groups run from the most specific to the broadest.
  /// In a group, the first scope the key takes for which `set` gives a value stands for the group;
  /// the default stands for the last group when none of its scopes sets the key. The combine rule
  /// then chooses among the groups' values. `set` gives the value a scope sets, of the key's type.
  public func value(in groups: [[String]], set: (String) -> SettingValue?) -> SettingValue {
    var values = groups.compactMap { $0.lazy.filter(takes).compactMap(set).first }
    if let last = groups.last, last.lazy.filter(takes).compactMap(set).first == nil {
      values.append(defaultValue)
    }
    let number = { (value: SettingValue) -> Double in
      switch value {
      case .integer(let number): Double(number)
      case .number(let number): number
      default: 0
      }
    }
    let rank = { (value: SettingValue) -> Double in
      switch (stricter, value) {
      case (.boolean(let strict)?, .boolean(let flag)): flag == strict ? 0 : 1
      case (.lower?, _): number(value)
      case (.higher?, _): -number(value)
      case (.order(let ranked)?, .text(let text)):
        Double(ranked.firstIndex(of: text) ?? ranked.count)
      default: 0
      }
    }
    let chosen =
      switch combine {
      case .mostSpecific: values.first
      case .smallest: values.min { number($0) < number($1) }
      case .strictest: values.min { rank($0) < rank($1) }
      }
    return chosen ?? defaultValue
  }
}
