import Foundation

/// One design configuration file, Keel's default or an app's override (`spec/design/README.md`).
/// Reading it checks only what refuses a whole file; every value in it is validated when it is
/// resolved, so one bad value never discards the rest.
public struct DesignConfiguration: Sendable, Equatable {
  let root: [String: Node]

  /// Keel's default configuration, `spec/design/default.json`, compiled into this package.
  public static let keelDefault: DesignConfiguration = {
    // The default is valid and complete, which this package's tests check, so the empty
    // configuration below is never used; it keeps a broken build from trapping.
    (try? DesignConfiguration(data: Data(PackageResources.default_json)))
      ?? DesignConfiguration(root: [:])
  }()

  init(root: [String: Node]) {
    self.root = root
  }

  /// Reads a configuration from its bytes. Throws `DesignFileError.jsonInvalid` unless the bytes are
  /// one JSON object in UTF-8, and `formatVersionMissing` or `formatVersionUnsupported` unless its
  /// `formatVersion` is 1.
  public init(data: Data) throws(DesignFileError) {
    guard String(validating: data, as: UTF8.self) != nil,
      let node = try? JSONDecoder().decode(Node.self, from: data), case .object(let root) = node
    else { throw .jsonInvalid }
    guard let version = root["formatVersion"] else { throw .formatVersionMissing }
    guard version == .number(1) else { throw .formatVersionUnsupported }
    self.root = root
  }

  /// Reads a configuration file. Throws `DesignFileError.unreadable` when the file cannot be read,
  /// and otherwise what `init(data:)` throws.
  public init(contentsOf url: URL) throws(DesignFileError) {
    let data: Data
    do { data = try Data(contentsOf: url) } catch { throw .unreadable }
    try self.init(data: data)
  }
}

/// Why a configuration file was refused whole. The default applies alone in its place.
public enum DesignFileError: Error, Sendable, Equatable {
  /// The file cannot be read (`file_unreadable`).
  case unreadable
  /// The bytes are not one JSON object in UTF-8 (`json_invalid`).
  case jsonInvalid
  /// The file has no `formatVersion` (`format_version_missing`).
  case formatVersionMissing
  /// The file's `formatVersion` is not one this version of Keel reads
  /// (`format_version_unsupported`).
  case formatVersionUnsupported

  /// The refusal as the diagnostic `spec/design/README.md` section 6 defines.
  public var diagnostic: DesignDiagnostic {
    switch self {
    case .unreadable: return DesignDiagnostic(severity: .error, code: "file_unreadable", path: "")
    case .jsonInvalid: return DesignDiagnostic(severity: .error, code: "json_invalid", path: "")
    case .formatVersionMissing:
      return DesignDiagnostic(
        severity: .error, code: "format_version_missing", path: "formatVersion")
    case .formatVersionUnsupported:
      return DesignDiagnostic(
        severity: .error, code: "format_version_unsupported", path: "formatVersion")
    }
  }
}

/// One problem with a configuration value, as `spec/design/README.md` section 6 defines it. No
/// diagnostic is meant for the person using the app.
public struct DesignDiagnostic: Sendable, Hashable {
  /// How bad the problem is.
  public enum Severity: String, Sendable, Hashable {
    /// The value, or the file, is left out.
    case error
    /// The key or member is ignored.
    case warning
  }

  /// How bad the problem is.
  public let severity: Severity
  /// The code from the table in section 6, such as `type_mismatch`.
  public let code: String
  /// The key path, such as `color.edge`; `formatVersion` for the format-version codes, and empty
  /// for `file_unreadable` and `json_invalid`.
  public let path: String
  /// The appearance member at fault, as written, when the problem is in one member; nil otherwise.
  public let appearance: String?

  init(severity: Severity, code: String, path: String, appearance: String? = nil) {
    self.severity = severity
    self.code = code
    self.path = path
    self.appearance = appearance
  }
}

/// A JSON value as read from a configuration file.
enum Node: Sendable, Equatable, Decodable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([Node])
  case object([String: Node])

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([Node].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: Node].self))
    }
  }
}
