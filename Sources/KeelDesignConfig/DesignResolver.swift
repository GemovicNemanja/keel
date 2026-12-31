/// A design resolved in every appearance: what an app draws with.
public struct ResolvedDesign: Sendable, Equatable {
  /// The appearances the design supports: light, dark or both. With one, the app always draws it.
  public let appearances: [DesignAppearance]
  let tokensByAppearance: [DesignAppearance: DesignTokens]

  /// The tokens of one appearance.
  public func tokens(_ appearance: DesignAppearance) -> DesignTokens {
    tokensByAppearance[appearance] ?? DesignTokens(values: Values(table: [:]))
  }
}

/// Merges an app's configuration over a base and resolves it (`spec/design/README.md` sections 3
/// to 6).
public enum DesignResolver {
  /// Merges `override` over `base`, Keel's default unless given, and resolves every appearance.
  /// Pure and synchronous. Each invalid value of `override` is reported and left out, so its key
  /// keeps the base's value; `base` is trusted to be valid, as Keel's default is.
  public static func resolve(
    _ override: DesignConfiguration?, over base: DesignConfiguration = .keelDefault
  ) -> (design: ResolvedDesign, diagnostics: [DesignDiagnostic]) {
    var unused: [DesignDiagnostic] = []
    var diagnostics: [DesignDiagnostic] = []
    let baseLeaves = Schema.validate(base.root, &unused)
    let overLeaves = override.map { Schema.validate($0.root, &diagnostics) } ?? [:]
    var resolution = Resolution(base: baseLeaves, over: overLeaves)
    var tokens: [DesignAppearance: DesignTokens] = [:]
    for appearance in DesignAppearance.allCases {
      tokens[appearance] = DesignTokens(values: Values(table: resolution.table(appearance)))
    }
    for diagnostic in resolution.diagnostics where !diagnostics.contains(diagnostic) {
      diagnostics.append(diagnostic)
    }
    let names = tokens[.light]?.values.names("appearances") ?? []
    let design = ResolvedDesign(
      appearances: names.compactMap(DesignAppearance.init), tokensByAppearance: tokens)
    return (design, diagnostics)
  }
}

/// The merged configuration and the values of it dropped so far, resolved one appearance at a
/// time. An alias that fails drops the override's values it came from in that appearance, and the
/// key is resolved again (section 4); every retry drops at least one value, so it ends.
private struct Resolution {
  let base: Leaves
  let over: Leaves
  var dropped: Set<[String]> = []
  var diagnostics: [DesignDiagnostic] = []

  /// The value read at a key in one appearance, and where it came from.
  struct Entry {
    let path: String
    let value: Value
    let member: String?
    let overridden: Bool
  }

  struct Retry: Error {}

  init(base: Leaves, over: Leaves) {
    self.base = base
    self.over = over
  }

  mutating func table(_ appearance: DesignAppearance) -> [String: Resolved] {
    var table: [String: Resolved] = [:]
    for path in Schema.leaves.keys.sorted() {
      while true {
        do {
          table[path] = try resolve(path, appearance, chain: [])
          break
        } catch {}
      }
    }
    // Heat ramps are derived, never written (section 5).
    if case .levels(let levels)? = table["data.heat-levels"] {
      for hue in Schema.hueNames {
        guard case .color(let color)? = table["data.hue.\(hue)"] else { continue }
        table["data.heat.\(hue)"] = .colors(levels.map(color.tinted))
      }
    }
    // So are solid steps: each hue laid over the surface of the same appearance.
    if case .levels(let levels)? = table["data.step-levels"],
      case .color(let surface)? = table["color.surface"]
    {
      for hue in Schema.hueNames {
        guard case .color(let color)? = table["data.hue.\(hue)"] else { continue }
        table["data.step.\(hue)"] = .colors(levels.map { color.blended(over: surface, $0) })
      }
    }
    return table
  }

  // The merged value in an appearance (section 3): the override's member, then the base's, then
  // for a contrast appearance the same for its base appearance. A plain override replaces every
  // appearance; a plain base value stands for light and dark only.
  func entry(_ path: String, _ appearance: DesignAppearance) -> Entry? {
    let over = dropped.contains([path, appearance.rawValue]) ? nil : over[path]
    if case .plain(let value)? = over {
      return Entry(path: path, value: value, member: nil, overridden: true)
    }
    for read in [appearance, appearance.base].compactMap({ $0 }) {
      if case .members(let members)? = over, let value = members[read] {
        return Entry(path: path, value: value, member: read.rawValue, overridden: true)
      }
      switch base[path] {
      case .plain(let value)? where read.base == nil:
        return Entry(path: path, value: value, member: nil, overridden: false)
      case .members(let members)?:
        if let value = members[read] {
          return Entry(path: path, value: value, member: read.rawValue, overridden: false)
        }
      default: break
      }
    }
    return nil
  }

  mutating func resolve(_ path: String, _ appearance: DesignAppearance, chain: [Entry])
    throws(Retry) -> Resolved?
  {
    guard let entry = entry(path, appearance), let kind = Schema.leaves[path] else { return nil }
    if let start = chain.firstIndex(where: { $0.path == path }) {
      return try fail(Array(chain[start...]), "alias_cycle", appearance)
    }
    return try value(entry.value, kind, appearance, chain: chain + [entry])
  }

  mutating func value(_ value: Value, _ kind: Kind, _ appearance: DesignAppearance, chain: [Entry])
    throws(Retry) -> Resolved?
  {
    switch value {
    case .hex(let color): return .color(color)
    case .number(let number): return .number(number)
    case .names(let names): return .names(names)
    case .levels(let levels): return .levels(levels)
    case .alias(let text):
      let target = String(text.dropFirst().dropLast())
      guard let targetKind = Schema.leaves[target] else {
        return try fail(Array(chain.suffix(1)), "alias_unknown_target", appearance)
      }
      guard targetKind == kind else {
        return try fail(Array(chain.suffix(1)), "alias_type_mismatch", appearance)
      }
      return try resolve(target, appearance, chain: chain)
    case .tint(let inner, let opacity):
      guard case .color(let color)? = try self.value(inner, .color, appearance, chain: chain)
      else { return nil }
      return .color(color.tinted(opacity))
    case .shadow(let x, let y, let blur, let spread, let inner):
      guard case .color(let color)? = try self.value(inner, .color, appearance, chain: chain)
      else { return nil }
      return .shadow(DesignShadow(x: x, y: y, blur: blur, spread: spread, color: color))
    }
  }

  // Drops the override's values among `entries` in this appearance and asks for a retry. The
  // base never fails on its own, so with nothing to drop the key is left without a value.
  mutating func fail(_ entries: [Entry], _ code: String, _ appearance: DesignAppearance)
    throws(Retry) -> Resolved?
  {
    let culprits = entries.filter(\.overridden)
    guard !culprits.isEmpty else { return nil }
    for entry in culprits {
      dropped.insert([entry.path, appearance.rawValue])
      let diagnostic = DesignDiagnostic(
        severity: .error, code: code, path: entry.path, appearance: entry.member)
      if !diagnostics.contains(diagnostic) { diagnostics.append(diagnostic) }
    }
    throw Retry()
  }
}
