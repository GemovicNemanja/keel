/// The cases that failed a check, each with its message. Described one case per line, so a failing
/// test names every case that disagrees before it fails.
public struct Failures: Error, Sendable, Equatable, CustomStringConvertible {
  /// One failed case.
  public struct Failure: Sendable, Equatable {
    /// The case's name.
    public let name: String
    /// What the check threw, in words.
    public let message: String
  }

  /// Every failed case, in manifest order.
  public let failures: [Failure]

  /// The count of failed cases, then each case's name and message on a line of its own.
  public var description: String {
    (["\(failures.count) case(s) failed:"] + failures.map { "  \($0.name): \($0.message)" })
      .joined(separator: "\n")
  }
}

/// Why a code list disagrees with the strings a schema or registry lists.
public enum ListMismatch: Error, Sendable, Equatable, CustomStringConvertible {
  /// The listed value is not an array of strings.
  case notAStringList(JSONValue)
  /// Listed strings the code lacks, and code strings the list lacks, each in their own order.
  case differs(missing: [String], extra: [String])

  /// The mismatch in words.
  public var description: String {
    switch self {
    case .notAStringList(let listed):
      return
        "expected an array of strings, found \(listed.compactText)"
    case .differs(let missing, let extra):
      return "the code disagrees with the list: missing \(missing), extra \(extra)"
    }
  }
}

/// Checks that a code's values, such as the raw values of every case of an enum, are exactly the
/// strings a schema's `enum` or a registry lists, in both directions. Throws `ListMismatch` when
/// `listed` is not an array of strings or the two differ.
public func enumMatches(_ values: [String], _ listed: JSONValue) throws(ListMismatch) {
  guard let elements = listed.array else { throw .notAStringList(listed) }
  var strings: [String] = []
  for element in elements {
    guard let string = element.string else { throw .notAStringList(listed) }
    strings.append(string)
  }
  let missing = strings.filter { !values.contains($0) }
  let extra = values.filter { !strings.contains($0) }
  if !missing.isEmpty || !extra.isEmpty { throw .differs(missing: missing, extra: extra) }
}
