/// Why a spec document could not be read, a manifest could not be loaded or an input could not be
/// built. Apart from `specFolderNotFound`, every case means the spec file or the manifest is wrong,
/// not the code under test.
public enum FixtureError: Error, Sendable, Equatable, CustomStringConvertible {
  /// No folder named `spec` encloses the given path.
  case specFolderNotFound(from: String)
  /// A file could not be read.
  case read(path: String, reason: String)
  /// A file is not the JSON it should be.
  case json(path: String, reason: String)
  /// A manifest's `formatVersion` is missing or is not 1 (`spec/conventions/README.md`).
  case unsupportedFormatVersion(path: String)
  /// A manifest has no `cases` array, or an empty one.
  case noCases(path: String)
  /// A case is not an object with a `name` and a `covers` string.
  case malformedCase(path: String, index: Int)
  /// Two cases of a manifest share a name.
  case duplicateCaseName(path: String, name: String)
  /// A case has no `input` member.
  case noInput(path: String, name: String)
  /// An input is not exactly one of the forms `spec/conventions/fixtures.schema.json` defines.
  case unknownInputForm(JSONValue)
  /// A stored file's path is not under the manifest's `files/` folder, or holds a name the
  /// manifest schema does not allow.
  case storedPathOutsideFiles(String)
  /// An edit's `replace` does not occur exactly once in the text it applies to.
  case editNotUnique(replace: String, occurrences: Int)
  /// An edit applies to bytes that are not UTF-8.
  case editOnBinary(path: String)
  /// A generated input's `length` is shorter than its prefix and suffix together.
  case generateTooShort(length: Int, fixed: Int)
  /// A generated input's bytes do not hash to its `sha256`.
  case digestMismatch(expected: String, actual: String)
  /// A JSON pointer is malformed or names nothing in the document.
  case pointer(String)
  /// A case's input could not be built; the error says why.
  indirect case inCase(name: String, FixtureError)

  /// The error in words, naming the file, the case or the input at fault.
  public var description: String {
    switch self {
    case .specFolderNotFound(let from):
      return "no folder named spec encloses \(from); pass the folder's URL to SpecFolder(url:)"
    case .read(let path, let reason): return "cannot read \(path): \(reason)"
    case .json(let path, let reason): return "\(path) is not valid JSON: \(reason)"
    case .unsupportedFormatVersion(let path): return "\(path) does not have formatVersion 1"
    case .noCases(let path): return "\(path) holds no cases"
    case .malformedCase(let path, let index):
      return "case \(index) in \(path) is not an object with a name and a covers string"
    case .duplicateCaseName(let path, let name): return "\(path) has two cases named \(name)"
    case .noInput(let path, let name): return "case \(name) in \(path) has no input"
    case .unknownInputForm(let input):
      return "not exactly one input form: \(input.compactText)"
    case .storedPathOutsideFiles(let path): return "stored file \(path) is not under files/"
    case .editNotUnique(let replace, let occurrences):
      return "edit \(String(reflecting: replace)) occurs \(occurrences) times, not once"
    case .editOnBinary(let path): return "an edit applies to \(path), which is not UTF-8"
    case .generateTooShort(let length, let fixed):
      return "generated length \(length) is below the \(fixed) bytes of its prefix and suffix"
    case .digestMismatch(let expected, let actual):
      return "generated input hashes to \(actual), not \(expected)"
    case .pointer(let pointer): return "nothing at JSON pointer \(String(reflecting: pointer))"
    case .inCase(let name, let error): return "case \(name): \(error)"
    }
  }
}
