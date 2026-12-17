import KeelFixtures
import KeelJSONSchema
import Testing

@testable import KeelMCP

// spec/jsonrpc/faults.json against its schema, its own rules and the server's fault table.
@Suite struct RegistryTests {
  @Test func theRegistryValidatesAgainstItsSchema() throws {
    let spec = try SpecFolder.keel()
    let schema = try JSONSchema(JSON(spec.json("jsonrpc/faults.schema.json")))
    try schema.validate(JSON(spec.json("jsonrpc/faults.json")))
  }

  @Test func namesAreUniqueAndSorted() throws {
    let names = try Registry.load().entries.map(\.name)
    #expect(names == names.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) })
    #expect(Set(names).count == names.count)
  }

  @Test func everyFaultCarriesTheRegistrysCodeAndMessage() throws {
    let entries = try Registry.load().entries
    #expect(entries.map(\.name) == Fault.allCases.map(\.rawValue))
    for (entry, fault) in zip(entries, Fault.allCases) {
      #expect(entry.code == fault.code, "\(entry.name)")
      #expect(entry.message == fault.message, "\(entry.name)")
    }
  }

  @Test func aFaultAnswerHasTheJSONRPCShape() throws {
    let answer = Fault.methodNotFound.answer(
      id: .integer(7), data: .object(["method": .string("x")]))
    #expect(
      answer
        == .object([
          "jsonrpc": .string("2.0"), "id": .integer(7),
          "error": .object([
            "code": .integer(-32601), "message": .string(Fault.methodNotFound.message),
            "data": .object(["method": .string("x")]),
          ]),
        ]))
    #expect(Fault.notJSON.answer(id: .null)["error"]?["data"] == nil)
  }
}
