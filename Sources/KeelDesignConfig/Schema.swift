import Foundation

/// The token type of a leaf (`spec/design/README.md` section 2, token types).
enum Kind: Sendable {
  case color, dimension, factor, fraction, duration, tracking, weight, shadow, heatLevels,
    stepLevels
  case family, hueOrder, appearances, surfaces

  /// Whether an alias may stand for a value of this type.
  var aliasable: Bool {
    [.color, .dimension, .factor, .fraction, .duration, .tracking, .weight, .shadow].contains(self)
  }
  /// Whether the type takes plain values only, never an appearance object.
  var appearanceIndependent: Bool { [.family, .hueOrder, .appearances, .surfaces].contains(self) }
}

/// A plain value that passed validation; aliases are still unresolved.
enum Value: Sendable, Equatable {
  case hex(DesignColor)
  case alias(String)
  indirect case tint(Value, opacity: Double)
  case number(Double)
  indirect case shadow(x: Double, y: Double, blur: Double, spread: Double, color: Value)
  case names([String])
  case levels([Double])
}

/// A leaf as a file writes it: one plain value, or one per appearance.
enum Leaf: Sendable, Equatable {
  case plain(Value)
  case members([DesignAppearance: Value])
}

/// The leaves of a file that passed validation, by key path.
typealias Leaves = [String: Leaf]

/// Why a value failed validation: its diagnostic code.
enum Problem: String, Error {
  case typeMismatch = "type_mismatch"
  case outOfRange = "value_out_of_range"
}

/// The key paths of format version 1 and the token type of each, as `design.schema.json` defines
/// them; the tests compare the two.
enum Schema {
  static let leaves: [String: Kind] = {
    var table: [String: Kind] = [
      "appearances": .appearances, "data.hue-order": .hueOrder, "data.heat-levels": .heatLevels,
      "data.step-levels": .stepLevels,
      "type.family.text": .family, "type.family.mono": .family, "glass.surfaces": .surfaces,
      "glass.backdrop-blur": .dimension, "glass.backdrop-saturation": .factor,
      "glass.menu-panel.shadow": .shadow, "glass.menu-panel.radius": .dimension,
      "glass.menu-switch.selected-shadow": .shadow,
      "motion.pressed-opacity": .fraction, "motion.rise": .dimension, "motion.drop": .dimension,
    ]
    let groups: [(String, Kind, String)] = [
      (
        "color", .color,
        "canvas surface inset raised edge control-edge ink body muted action action-text accent "
          + "accent-bg ok ok-bg warn warn-bg danger danger-bg danger-border danger-fill on-danger "
          + "paper-border paper-ink"
      ),
      ("data.hue", .color, hueNames.joined(separator: " ")),
      ("data", .color, "grid goal missing missing-ring empty over"),
      ("type.size", .dimension, "display title metric heading body caption section mono"),
      ("type.weight", .weight, "regular medium semibold bold"),
      (
        "type.line-height", .factor,
        "display tight heading standard normal relaxed notice code"
      ),
      ("type.tracking", .tracking, "display title wordmark"),
      ("space", .dimension, "2 4 6 8 10 12 16 20 24"),
      ("radius", .dimension, "sm md lg xl"),
      ("shadow", .shadow, "floating selected tooltip"),
      ("brand", .color, "mark mark-back wordmark wordmark-rest"),
      ("glass.menu-panel", .color, "fill border highlight solid.fill solid.border"),
      (
        "glass.menu-switch", .color,
        "track track-border track-highlight selected selected-border selected-highlight "
          + "solid.track solid.track-border solid.selected solid.selected-border"
      ),
    ]
    for (group, kind, keys) in groups {
      for key in keys.split(separator: " ") { table["\(group).\(key)"] = kind }
    }
    for spring in springs {
      table["motion.\(spring).duration"] = .duration
      table["motion.\(spring).bounce"] = .fraction
    }
    for key in "press-release fade fade-out tooltip-in tooltip-out spin-period".split(
      separator: " ")
    {
      table["motion.\(key)"] = .duration
    }
    return table
  }()

  /// Every path that names a group: each proper prefix of a leaf's path.
  static let groups: Set<String> = Set(
    leaves.keys.flatMap { path in
      let keys = path.split(separator: ".")
      return (1..<keys.count).map { keys[..<$0].joined(separator: ".") }
    })

  /// The motion tokens that are springs, each a duration and a bounce (section 7.5).
  static let springs = ["select-front", "select-back", "state", "reveal-in", "reveal-out", "list"]

  /// The hue families in hue order, then the three earlier hues (section 7.2).
  static let hueNames = [
    "sky", "blue", "indigo", "violet", "pink", "fuchsia", "teal", "cyan", "green", "lime", "amber",
    "orange", "slate",
  ]
  static let names: [Kind: [String]] = [
    .hueOrder: hueNames, .appearances: ["light", "dark"], .surfaces: ["menu-panel", "menu-switch"],
  ]

  /// Validates every value of a file, keeping those that pass and reporting the rest.
  static func validate(_ root: [String: Node], _ diagnostics: inout [DesignDiagnostic]) -> Leaves {
    var found: [String: Leaf] = [:]
    walk(root, prefix: "", into: &found, &diagnostics)
    return found
  }

  private static func walk(
    _ group: [String: Node], prefix: String, into found: inout Leaves,
    _ diagnostics: inout [DesignDiagnostic]
  ) {
    for key in group.keys.sorted() {
      guard let node = group[key] else { continue }
      let path = prefix.isEmpty ? key : "\(prefix).\(key)"
      func report(_ problem: Problem, _ member: String? = nil) {
        diagnostics.append(
          .init(severity: .error, code: problem.rawValue, path: path, appearance: member))
      }
      if path == "formatVersion" {
        continue
      } else if path == "$schema" || path == "description" {
        guard case .string = node else {
          report(.typeMismatch)
          continue
        }
      } else if let kind = leaves[path] {
        guard case .object(let members) = node, isAppearanceObject(members, kind) else {
          do { found[path] = .plain(try plain(node, kind)) } catch { report(error) }
          continue
        }
        if kind.appearanceIndependent || members.isEmpty {
          report(.typeMismatch)
          continue
        }
        var kept: [DesignAppearance: Value] = [:]
        for name in members.keys.sorted() {
          guard let appearance = DesignAppearance(rawValue: name), let member = members[name] else {
            diagnostics.append(
              .init(severity: .warning, code: "unknown_appearance", path: path, appearance: name))
            continue
          }
          do { kept[appearance] = try plain(member, kind) } catch { report(error, name) }
        }
        if !kept.isEmpty { found[path] = .members(kept) }
      } else if groups.contains(path) {
        guard case .object(let members) = node else {
          report(.typeMismatch)
          continue
        }
        walk(members, prefix: path, into: &found, &diagnostics)
      } else {
        diagnostics.append(.init(severity: .warning, code: "unknown_key", path: path))
      }
    }
  }

  // A tint names `color` and a shadow names one of its members; any other object at a leaf is an
  // appearance object (section 2).
  private static func isAppearanceObject(_ members: [String: Node], _ kind: Kind) -> Bool {
    switch kind {
    case .color: return members["color"] == nil
    case .shadow:
      return !members.keys.contains { ["x", "y", "blur", "spread", "color"].contains($0) }
    default: return true
    }
  }

  /// A plain value of the given type, or the problem with it.
  static func plain(_ node: Node, _ kind: Kind) throws(Problem) -> Value {
    if kind.aliasable, case .string(let text) = node, isAlias(text) { return .alias(text) }
    switch (kind, node) {
    case (.color, .string(let text)):
      guard let color = DesignColor(hex: text) else { throw .outOfRange }
      return .hex(color)
    case (.color, .object(let members)):
      guard Set(members.keys) == ["color", "opacity"], let inner = members["color"],
        case .string = inner, case .number(let opacity)? = members["opacity"]
      else { throw .typeMismatch }
      let color = try plain(inner, .color)
      guard (0...1).contains(opacity) else { throw .outOfRange }
      return .tint(color, opacity: opacity)
    case (.dimension, .number(let value)), (.factor, .number(let value)),
      (.duration, .number(let value)):
      guard value >= 0 else { throw .outOfRange }
      return .number(value)
    case (.fraction, .number(let value)):
      guard (0...1).contains(value) else { throw .outOfRange }
      return .number(value)
    case (.tracking, .number(let value)):
      return .number(value)
    case (.weight, .number(let value)):
      guard (1...1000).contains(value), value.rounded() == value else { throw .outOfRange }
      return .number(value)
    case (.shadow, .object(let members)):
      let numbers = ["x", "y", "blur", "spread"].compactMap { key -> Double? in
        if case .number(let value)? = members[key] { return value }
        return nil
      }
      guard members.count == 5, numbers.count == 4, let color = members["color"] else {
        throw .typeMismatch
      }
      let value = try plain(color, .color)
      guard numbers[2] >= 0 else { throw .outOfRange }
      return .shadow(
        x: numbers[0], y: numbers[1], blur: numbers[2], spread: numbers[3], color: value)
    case (.heatLevels, .array(let items)):
      let levels = try numbers(items)
      guard levels.count == 5, levels.allSatisfy({ $0 > 0 && $0 <= 1 }),
        zip(levels, levels.dropFirst()).allSatisfy({ $0 < $1 })
      else { throw .outOfRange }
      return .levels(levels)
    case (.stepLevels, .array(let items)):
      let levels = try numbers(items)
      guard levels.count == 6, levels.allSatisfy({ $0 > 0 && $0 < 1 }),
        zip(levels, levels.dropFirst()).allSatisfy({ $0 < $1 })
      else { throw .outOfRange }
      return .levels(levels)
    case (.family, .array(let items)), (.hueOrder, .array(let items)),
      (.appearances, .array(let items)), (.surfaces, .array(let items)):
      let strings = try items.map { item throws(Problem) -> String in
        guard case .string(let text) = item else { throw .typeMismatch }
        return text
      }
      let allowed = names[kind]
      guard strings.allSatisfy({ allowed?.contains($0) ?? !$0.isEmpty }),
        allowed == nil || Set(strings).count == strings.count,
        !strings.isEmpty || kind == .surfaces
      else { throw .outOfRange }
      return .names(strings)
    default:
      throw .typeMismatch
    }
  }

  private static func numbers(_ items: [Node]) throws(Problem) -> [Double] {
    try items.map { item throws(Problem) -> Double in
      guard case .number(let value) = item else { throw .typeMismatch }
      return value
    }
  }

  /// Whether `text` has the form `{group.key}` (section 4).
  static func isAlias(_ text: String) -> Bool {
    guard text.hasPrefix("{"), text.hasSuffix("}"), text.count > 2 else { return false }
    let keys = text.dropFirst().dropLast().split(separator: ".", omittingEmptySubsequences: false)
    return keys.count >= 2
      && keys.allSatisfy { key in
        guard let first = key.unicodeScalars.first, first != "-" else { return false }
        return key.unicodeScalars.allSatisfy {
          ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-"
        }
      }
  }
}
