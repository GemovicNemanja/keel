import Foundation

/// The list of images a snapshot run drew, written beside them as `index.json` for a person or an
/// agent to find each image and what it shows, and the choice of which images a run draws.
public struct SnapshotIndex {
  /// A sentence about how the images were drawn, written first; nil for none.
  public var note: String?
  /// One entry an image: its file, its pixel size and the labels the run gave it.
  public private(set) var images: [[String: String]] = []

  /// An empty index with `note`.
  public init(note: String? = nil) {
    self.note = note
  }

  /// Lists `snapshot`, written as `file`, with `labels` such as its screen and appearance, and its
  /// pixel size. A label named `file`, `pixelsWide` or `pixelsHigh` is replaced. Throws nothing.
  public mutating func add(_ snapshot: Snapshot, file: String, labels: [String: String] = [:]) {
    var entry = labels
    entry["file"] = file
    entry["pixelsWide"] = String(snapshot.pixelsWide)
    entry["pixelsHigh"] = String(snapshot.pixelsHigh)
    images.append(entry)
  }

  /// The index as JSON, its keys sorted, so two runs of the same images give the same bytes.
  /// Throws when it cannot be encoded.
  public func json() throws -> Data {
    var object: [String: Any] = ["images": images]
    if let note { object["note"] = note }
    return try JSONSerialization.data(
      withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
  }

  /// Writes the index to `index.json` in `folder`. Throws when it cannot be written.
  public func write(to folder: URL) throws {
    try json().write(to: folder.appendingPathComponent("index.json"))
  }

  /// The folder a run writes its images to: the path in `environment` under `key`, which the
  /// run's `make` target sets to a new temporary folder; nil when it is unset or empty, and the
  /// images are drawn and checked but not written. Throws nothing.
  public static func folder(_ environment: [String: String], key: String) -> URL? {
    guard let path = environment[key], !path.isEmpty else { return nil }
    return URL(fileURLWithPath: path, isDirectory: true)
  }

  /// Whether a run draws the image named `name`: every image when `only` is nil or empty,
  /// otherwise the images whose name starts with one of its comma-separated prefixes, for a
  /// quicker look at a few. Throws nothing.
  public static func draws(_ name: String, only: String?) -> Bool {
    let prefixes = (only ?? "").split(separator: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
    return prefixes.isEmpty || prefixes.contains { name.hasPrefix($0) }
  }
}
