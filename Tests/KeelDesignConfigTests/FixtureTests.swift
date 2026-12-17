import Foundation
import KeelFixtures
import Testing

@testable import KeelDesignConfig

// Every case of spec/design/fixtures/, the layering corpus any reader of the format passes, as one
// parameterised test case each.
@Suite struct FixtureTests {
  struct NoFixtures: Error {}

  /// The fixture files, sorted; an empty folder fails rather than testing nothing.
  static func names() throws -> [String] {
    let folder = try spec().path("design/fixtures").path
    let names = try FileManager.default.contentsOfDirectory(atPath: folder)
      .filter { $0.hasSuffix(".json") }.sorted()
    guard !names.isEmpty else { throw NoFixtures() }
    return names
  }

  @Test(arguments: try names())
  func resolvesAsExpected(_ name: String) throws {
    let spec = try spec()
    let fixture = try spec.json("design/fixtures/\(name)")
    let input = try #require(fixture["input"])
    let expected = try #require(fixture["expected"])
    let defaultPath = try #require(input["default"]?.string)
    let base = try DesignConfiguration(contentsOf: spec.path("design/fixtures/\(defaultPath)"))

    var override: DesignConfiguration?
    var refusals: [DesignDiagnostic] = []
    do {
      switch input["override"] {
      case .string(let path)?:
        override = try DesignConfiguration(contentsOf: spec.path("design/fixtures/\(path)"))
      case .object(let members)?:
        override = try DesignConfiguration(data: Data(try jsonText(.object(members)).utf8))
      default:
        #expect(input["override"] == .null)
      }
    } catch let error as DesignFileError {
      refusals = [error.diagnostic]
    }
    #expect(expected["refused"] == .bool(!refusals.isEmpty))

    let (design, diagnostics) = DesignResolver.resolve(override, over: base)
    let wanted = try #require(expected["diagnostics"]?.array).map { item in
      DesignDiagnostic(
        severity: item["severity"]?.string == "warning" ? .warning : .error,
        code: item["code"]?.string ?? "", path: item["path"]?.string ?? "",
        appearance: item["appearance"]?.string)
    }
    #expect((refusals + diagnostics).map(line).sorted() == wanted.map(line).sorted())

    if let appearances = expected["appearances"] {
      #expect(.array(design.appearances.map { .string($0.rawValue) }) == appearances)
    }
    let resolved = try #require(expected["resolved"]?.object)
    #expect(!resolved.isEmpty)
    for (appearanceName, values) in resolved {
      let appearance = try #require(DesignAppearance(rawValue: appearanceName))
      for (path, value) in try #require(values.object) {
        #expect(design.value(path, appearance) == value, "\(appearanceName) \(path)")
      }
    }
  }
}
