import Foundation
import KeelFixtures
import Testing

@testable import KeelDesignConfig

// The default is complete and valid (spec/design/README.md section 5), the compiled-in copy is
// spec/design/default.json, and the key table this package resolves is the one the schema defines.
@Suite struct DefaultTests {
  @Test func compiledInDefaultIsTheSpecFile() throws {
    let file = try DesignConfiguration(contentsOf: spec().path("design/default.json"))
    #expect(file == DesignConfiguration.keelDefault)
    #expect(!DesignConfiguration.keelDefault.root.isEmpty)
  }

  @Test func defaultNamesEveryKeyPath() {
    var diagnostics: [DesignDiagnostic] = []
    let leaves = Schema.validate(DesignConfiguration.keelDefault.root, &diagnostics)
    #expect(Set(leaves.keys) == Set(Schema.leaves.keys))
    #expect(diagnostics.isEmpty)
  }

  @Test func defaultResolvesInEveryAppearanceWithNoDiagnostics() {
    // Resolving the default over itself validates each of its values as an app's file would be.
    for override in [nil, DesignConfiguration.keelDefault] {
      let (design, diagnostics) = DesignResolver.resolve(override)
      #expect(diagnostics.isEmpty)
      #expect(design.appearances == [.light, .dark])
      for appearance in DesignAppearance.allCases {
        let paths = Set(design.tokens(appearance).values.table.keys)
        let heat = DataHue.allCases.map { "data.heat.\($0.rawValue)" }
        let steps = DataHue.allCases.map { "data.step.\($0.rawValue)" }
        #expect(paths == Set(Schema.leaves.keys).union(heat).union(steps), "\(appearance)")
      }
    }
  }

  @Test func keyTableIsTheSchemas() throws {
    let schema = try spec().json("design/design.schema.json")
    let kinds: [String: Kind] = [
      "color": .color, "dimension": .dimension, "factor": .factor, "fraction": .fraction,
      "duration": .duration, "tracking": .tracking, "weight": .weight,
      "shadow": .shadow, "heat-levels": .heatLevels, "step-levels": .stepLevels, "family": .family,
      "hue-order": .hueOrder,
      "appearances": .appearances, "glass-surfaces": .surfaces,
    ]
    var found: [String: Kind] = [:]
    func walk(_ node: JSONValue, _ prefix: String) throws {
      for (key, property) in try #require(node["properties"]?.object) {
        let path = prefix.isEmpty ? key : "\(prefix).\(key)"
        if let reference = property["$ref"]?.string {
          let kind: Kind = try #require(kinds[String(reference.dropFirst("#/$defs/".count))])
          found[path] = kind
        } else if property["properties"] != nil {
          try walk(property, path)
        }
      }
    }
    try walk(schema, "")
    #expect(found == Schema.leaves)
  }

  @Test func namedListsAreTheSchemas() throws {
    let defs = try #require(spec().json("design/design.schema.json")["$defs"])
    func strings(_ pointer: String) throws -> [String] {
      try #require(defs.value(at: pointer).array).compactMap(\.string)
    }
    #expect(try strings("/hue-name/enum") == Schema.hueNames)
    #expect(try strings("/hue-name/enum") == DataHue.allCases.map(\.rawValue))
    #expect(try strings("/appearances/items/enum") == Schema.names[.appearances])
    #expect(try strings("/glass-surfaces/items/enum") == Schema.names[.surfaces])
    #expect(try strings("/glass-surfaces/items/enum") == GlassSurface.allCases.map(\.rawValue))
    #expect(
      try strings("/appearance-name/enum") == DesignAppearance.allCases.map(\.rawValue))
  }
}
