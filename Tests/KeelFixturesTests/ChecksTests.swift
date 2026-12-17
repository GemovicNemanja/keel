import KeelFixtures
import Testing

@Suite struct ChecksTests {
  static func listMismatch(_ values: [String], _ listed: JSONValue) -> ListMismatch? {
    do {
      try enumMatches(values, listed)
      return nil
    } catch {
      return error
    }
  }

  @Test func acceptsTheSameStringsInAnyOrder() {
    #expect(Self.listMismatch(["b", "a"], .array([.string("a"), .string("b")])) == nil)
  }

  @Test func refusesAMissingOrAnExtraValue() {
    let listed = JSONValue.array([.string("a"), .string("b")])
    #expect(Self.listMismatch(["a"], listed) == .differs(missing: ["b"], extra: []))
    #expect(Self.listMismatch(["a", "b", "c"], listed) == .differs(missing: [], extra: ["c"]))
    #expect(Self.listMismatch(["c"], listed) == .differs(missing: ["a", "b"], extra: ["c"]))
  }

  @Test func refusesAListThatIsNotOfStrings() {
    #expect(Self.listMismatch([], .string("a")) == .notAStringList(.string("a")))
    let mixed = JSONValue.array([.string("a"), .integer(1)])
    #expect(Self.listMismatch(["a"], mixed) == .notAStringList(mixed))
  }

  @Test func describesAMismatch() {
    #expect(ListMismatch.notAStringList(.integer(1)).description.hasSuffix("found 1"))
    #expect(
      ListMismatch.differs(missing: ["a"], extra: ["b"]).description
        == #"the code disagrees with the list: missing ["a"], extra ["b"]"#)
  }
}
