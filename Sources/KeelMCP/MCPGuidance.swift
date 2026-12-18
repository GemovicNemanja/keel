import KeelJSONSchema

/// What an agent reads before it uses a server's tools (`spec/jsonrpc/README.md`, Guidance): an
/// orientation, which the server also sends as its `instructions`, and sections the agent asks
/// for by id, each listed first in the contents with its size in bytes. The guidance is checked
/// against its caps once, when it is made.
public struct MCPGuidance: Sendable, Hashable {
  /// The orientation: the `instructions` the server sends and the document's `orientation`.
  public let orientation: String
  /// The sections, in the order the contents list them and the document carries them.
  public let sections: [MCPGuidanceSection]
  // Each section's object as the document carries it, and the contents listing them all.
  private let objects: [JSON]
  private let contents: JSON

  /// Guidance with its orientation and its sections in order.
  ///
  /// Throws `sectionIdInvalid` for an id other than dot-separated words of lowercase letters,
  /// digits and `_` that each start with a letter; `sectionRepeated` for an id already taken;
  /// `orientationOverCap` when the orientation's UTF-8 bytes pass `orientationCap`;
  /// `sectionOverCap` when a section's bytes, as the contents count them, pass its cap; and
  /// `documentOverCap` when the document with every section passes `documentCap`.
  public init(
    orientation: String, orientationCap: Int, sections: [MCPGuidanceSection], documentCap: Int
  ) throws(MCPGuidanceError) {
    var seen = Set<String>()
    for section in sections {
      guard Self.valid(section.id) else { throw .sectionIdInvalid(section.id) }
      guard seen.insert(section.id).inserted else { throw .sectionRepeated(section.id) }
    }
    let length = orientation.utf8.count
    guard length <= orientationCap else {
      throw .orientationOverCap(bytes: length, cap: orientationCap)
    }
    let objects = sections.map(\.object)
    var listed: [JSON] = []
    for (section, object) in zip(sections, objects) {
      let bytes = MCPStdio.encode(object).count
      guard bytes <= section.cap else {
        throw .sectionOverCap(id: section.id, bytes: bytes, cap: section.cap)
      }
      listed.append(
        .object([
          "id": .string(section.id), "title": .string(section.title), "bytes": .integer(bytes),
        ]))
    }
    self.orientation = orientation
    self.sections = sections
    self.objects = objects
    contents = .array(listed)
    let whole = MCPStdio.encode(.object(assemble(objects))).count
    guard whole <= documentCap else { throw .documentOverCap(bytes: whole, cap: documentCap) }
  }

  /// The guidance document carrying the sections `ids` names, each once, in the order of the
  /// sections: `orientation`, `contents` and `sections`. With no id it carries the contents
  /// alone. An app adds its own members beside these and wraps the document in its own result.
  ///
  /// Throws `sectionsUnknown` naming every id no section has, once each, in the order given.
  /// Ids compare byte for byte, in time linear in the request.
  public func document(sections ids: [String]) throws(MCPGuidanceError) -> [String: JSON] {
    // String equality is canonical equivalence, so ids are compared as their UTF-8 bytes.
    let known = Set(sections.map { Array($0.id.utf8) })
    var asked = Set<[UInt8]>()
    var unknown: [String] = []
    for id in ids {
      let bytes = Array(id.utf8)
      guard asked.insert(bytes).inserted, !known.contains(bytes) else { continue }
      unknown.append(id)
    }
    guard unknown.isEmpty else { throw .sectionsUnknown(unknown) }
    let carried = zip(sections, objects).filter { asked.contains(Array($0.0.id.utf8)) }.map(\.1)
    return assemble(carried)
  }

  private func assemble(_ carried: [JSON]) -> [String: JSON] {
    ["orientation": .string(orientation), "contents": contents, "sections": .array(carried)]
  }

  // Dot-separated words of lowercase ASCII letters, digits and "_", each starting with a letter.
  private static func valid(_ id: String) -> Bool {
    id.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { word in
      guard let first = word.utf8.first, (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(first)
      else { return false }
      return word.utf8.allSatisfy {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0)
          || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) || $0 == UInt8(ascii: "_")
      }
    }
  }
}

/// One section of the guidance: its id, its title and its text, and the most bytes it may take.
public struct MCPGuidanceSection: Sendable, Hashable {
  /// The id an agent asks for the section by, such as `workflow` or `formulas.functions`.
  public let id: String
  /// The section's title, listed in the contents.
  public let title: String
  /// The section's prose.
  public let text: String
  /// The most bytes the section may take: its object, `id`, `title` and `text`, as compact JSON.
  public let cap: Int

  /// A section with its cap.
  public init(id: String, title: String, text: String, cap: Int) {
    self.id = id
    self.title = title
    self.text = text
    self.cap = cap
  }

  var object: JSON {
    .object(["id": .string(id), "title": .string(title), "text": .string(text)])
  }
}

/// Why guidance was refused, or a request for sections it does not have.
public enum MCPGuidanceError: Error, Sendable, Equatable {
  /// A section id other than dot-separated words of lowercase letters, digits and `_`, each
  /// starting with a letter.
  case sectionIdInvalid(String)
  /// A section id already taken by an earlier section.
  case sectionRepeated(String)
  /// The orientation takes `bytes` UTF-8 bytes, more than its cap.
  case orientationOverCap(bytes: Int, cap: Int)
  /// The section takes `bytes` bytes, more than its cap.
  case sectionOverCap(id: String, bytes: Int, cap: Int)
  /// The document with every section takes `bytes` bytes, more than its cap.
  case documentOverCap(bytes: Int, cap: Int)
  /// Ids no section has, once each, in the order the request gave them.
  case sectionsUnknown([String])
}
