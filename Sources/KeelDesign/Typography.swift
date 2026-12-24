import AppKit
import CoreText
import KeelDesignConfig
import SwiftUI
import Synchronization

/// A step of the type scale (`type.size.*`, `spec/design/README.md` section 7.3). Every role but
/// `mono` sets the text face; `mono` sets the face for quoted data.
public enum TypeRole: String, CaseIterable, Sendable {
  /// A display number.
  case display
  /// A window's or sheet's title.
  case title
  /// A metric's value.
  case metric
  /// A panel heading.
  case heading
  /// Body text.
  case body
  /// Captions and meta lines.
  case caption
  /// Uppercase section labels; the app sets the case.
  case section
  /// Quoted data, in the face for quoted data.
  case mono
}

/// One of the design's four weights (`type.weight.*`).
public enum TypeWeight: String, CaseIterable, Sendable {
  /// Regular.
  case regular
  /// Medium.
  case medium
  /// Semibold.
  case semibold
  /// Bold.
  case bold
}

/// A face at a size, as the type tokens name it: the families in order of preference, the size in
/// points and the weight on the 1-1000 scale.
struct FaceSpec: Hashable, Sendable {
  let families: [String]
  let size: Double
  let weight: Int
}

extension DesignTokens {
  /// The face a role sets at a weight.
  func face(_ role: TypeRole, weight: TypeWeight) -> FaceSpec {
    let sizes = type.size
    let size: Double
    switch role {
    case .display: size = sizes.display
    case .title: size = sizes.title
    case .metric: size = sizes.metric
    case .heading: size = sizes.heading
    case .body: size = sizes.body
    case .caption: size = sizes.caption
    case .section: size = sizes.section
    case .mono: size = sizes.mono
    }
    let weights = type.weight
    let value: Int
    switch weight {
    case .regular: value = weights.regular
    case .medium: value = weights.medium
    case .semibold: value = weights.semibold
    case .bold: value = weights.bold
    }
    let families = role == .mono ? type.family.mono : type.family.text
    return FaceSpec(families: families, size: size, weight: value)
  }

  /// The font a role sets at a weight: the first family of the role's face that is installed or
  /// registered, at the weight nearest the token's, or the system face when none is.
  public func font(_ role: TypeRole, weight: TypeWeight = .regular) -> Font {
    Font(Faces.font(face(role, weight: weight)))
  }

  /// The AppKit font a role sets at a weight: the face `font(_:weight:)` finds, for measuring
  /// text and for drawing it outside SwiftUI, such as into an image.
  public func nsFont(_ role: TypeRole, weight: TypeWeight = .regular) -> NSFont {
    Faces.font(face(role, weight: weight)) as NSFont
  }
}

/// Finds the font a face names. Which face a spec finds is cached for the life of the process, by
/// name, since CoreText's fonts cannot cross threads in Swift's eyes and fonts by name are cheap.
enum Faces {
  /// The family names that stand for the platform's own faces.
  static let systemText = "system-ui"
  static let systemMono = "ui-monospace"

  /// A face found: the platform's text or monospaced face at a weight trait, or a font by its
  /// PostScript name.
  enum Found: Hashable, Sendable {
    case system(Double)
    case monospaced(Double)
    case named(String)
  }

  private static let cache = Mutex<[FaceSpec: Found]>([:])

  /// The font for a face at its size.
  static func font(_ face: FaceSpec) -> CTFont {
    let found: Found
    if let cached = cache.withLock({ $0[face] }) {
      found = cached
    } else {
      found = find(face)
      cache.withLock { $0[face] = found }
    }
    let size = CGFloat(face.size)
    switch found {
    case .system(let trait):
      return NSFont.systemFont(ofSize: size, weight: NSFont.Weight(CGFloat(trait))) as CTFont
    case .monospaced(let trait):
      return NSFont.monospacedSystemFont(ofSize: size, weight: NSFont.Weight(CGFloat(trait)))
        as CTFont
    case .named(let name):
      return CTFontCreateWithName(name as CFString, size, nil)
    }
  }

  /// The first family of `face` that is available, at the weight nearest the face's, or the
  /// system face.
  static func find(_ face: FaceSpec) -> Found {
    BundledFaces.registerOnce()
    let weight = trait(face.weight)
    for family in face.families {
      switch family {
      case systemText: return .system(weight)
      case systemMono: return .monospaced(weight)
      default:
        if let name = member(of: family, weight: weight) { return .named(name) }
      }
    }
    return .system(weight)
  }

  /// The PostScript name of the upright member of an installed or registered family whose weight
  /// is nearest `weight`, a CoreText weight trait, the one of normal width on a tie; nil when the
  /// family has no upright member.
  static func member(of family: String, weight: Double) -> String? {
    let query = CTFontDescriptorCreateWithAttributes(
      [kCTFontFamilyNameAttribute: family] as CFDictionary)
    let found = CTFontDescriptorCreateMatchingFontDescriptors(query, nil) as? [CTFontDescriptor]
    var best: (name: String, weight: Double, width: Double)?
    for descriptor in found ?? [] {
      let font = CTFontCreateWithFontDescriptor(descriptor, 12, nil)
      let name = CTFontCopyFamilyName(font) as String
      guard name.caseInsensitiveCompare(family) == .orderedSame,
        !CTFontGetSymbolicTraits(font).contains(.traitItalic)
      else { continue }
      let traits = CTFontCopyTraits(font) as? [CFString: Any]
      let distance = abs(((traits?[kCTFontWeightTrait] as? Double) ?? 0) - weight)
      let width = abs((traits?[kCTFontWidthTrait] as? Double) ?? 0)
      if best.map({ (distance, width) < ($0.weight, $0.width) }) ?? true {
        best = (CTFontCopyPostScriptName(font) as String, distance, width)
      }
    }
    return best?.name
  }

  /// A weight on the 1-1000 scale as a CoreText weight trait, the scale AppKit's named weights
  /// sit on; between two hundreds the trait is interpolated.
  static func trait(_ weight: Int) -> Double {
    let named: [Double] = [
      NSFont.Weight.ultraLight.rawValue, NSFont.Weight.thin.rawValue, NSFont.Weight.light.rawValue,
      NSFont.Weight.regular.rawValue, NSFont.Weight.medium.rawValue,
      NSFont.Weight.semibold.rawValue, NSFont.Weight.bold.rawValue, NSFont.Weight.heavy.rawValue,
      NSFont.Weight.black.rawValue,
    ].map(Double.init)
    let position = (Double(min(max(weight, 100), 900)) - 100) / 100
    let lower = Int(position.rounded(.down))
    let upper = min(lower + 1, named.count - 1)
    let fraction = position - Double(lower)
    return named[lower] + (named[upper] - named[lower]) * fraction
  }
}

/// The default text face's files, which Keel bundles (`spec/design/README.md` section 7.3), so
/// the default design draws the same on a Mac that has not installed them.
enum BundledFaces {
  /// The bundled font files.
  static var urls: [URL] {
    let found = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
    return found.sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private static let registered = Mutex(false)

  /// Registers the bundled files for this process, once. A face the Mac or the app already
  /// registered stays as it is: CoreText refuses the second registration, and lookups find
  /// either.
  static func registerOnce() {
    registered.withLock { done in
      guard !done else { return }
      done = true
      for url in urls {
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
  }
}

/// The space the design's line boxes add around a face's own line (`keelType` and `GreedyText`).
/// A line box is `multiple` times the size with the face's line centred in it, or the face's own
/// line with no multiple; SwiftUI lays out the face's own line, so the rest goes half above the
/// first line, half below the last and all of it between lines.
enum LineBox {
  /// The face's own line: its ascent and descent each rounded to a point, as SwiftUI lays it out.
  static func faceLine(_ font: CTFont) -> Double {
    Double(CTFontGetAscent(font).rounded() + CTFontGetDescent(font).rounded())
  }

  /// The space a line box of `multiple` times the face's size adds over the face's own line.
  static func extra(_ font: CTFont, multiple: Double?) -> Double {
    let line = faceLine(font)
    return max(0, (multiple.map { $0 * Double(CTFontGetSize(font)) } ?? line) - line)
  }
}

extension View {
  /// Sets this text in a role of the type scale at a weight, in lines `lineHeight` times its size
  /// apart (nil: the face's own line). The line height is the app's, since the design
  /// configuration holds none.
  public func keelType(_ role: TypeRole, weight: TypeWeight = .regular, lineHeight: Double? = nil)
    -> some View
  {
    modifier(KeelTypeModifier(role: role, weight: weight, lineHeight: lineHeight))
  }
}

private struct KeelTypeModifier: ViewModifier {
  let role: TypeRole
  let weight: TypeWeight
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  func body(content: Content) -> some View {
    let font = Faces.font(tokens.face(role, weight: weight))
    let extra = LineBox.extra(font, multiple: lineHeight)
    content
      .font(Font(font))
      .lineSpacing(extra)
      .padding(.vertical, extra / 2)
  }
}
