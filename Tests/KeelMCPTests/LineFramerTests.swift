import Testing

@testable import KeelMCP

// How reads cut the stream, which the corpus's byte streams cannot state: a test reads a file in
// one piece, and these feed the framer read by read.
@Suite struct LineFramerTests {
  // Every item the framer gives for `reads`, then at end of input.
  static func items(_ reads: [[UInt8]], limit: Int) -> [LineFramer.Item] {
    var framer = LineFramer(limit: limit)
    var items: [LineFramer.Item] = []
    for bytes in reads {
      framer.append(bytes)
      while let item = framer.next() { items.append(item) }
    }
    if let last = framer.finish() { items.append(last) }
    return items
  }

  static func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

  @Test func readsCutAnywhereGiveTheSameLines() {
    let stream = Self.bytes("one\ntwo\r\n\nthree")
    let whole = Self.items([stream], limit: 16)
    #expect(
      whole == [
        .line(Self.bytes("one")), .line(Self.bytes("two\r")), .line([]), .line(Self.bytes("three")),
      ])
    #expect(Self.items(stream.map { [$0] }, limit: 16) == whole)
    for cut in 0...stream.count {
      #expect(Self.items([Array(stream[..<cut]), Array(stream[cut...])], limit: 16) == whole)
    }
  }

  @Test func aLineOfExactlyTheLimitIsRead() {
    #expect(Self.items([Self.bytes("abcd\n")], limit: 4) == [.line(Self.bytes("abcd"))])
    #expect(
      Self.items([Self.bytes("abcd"), Self.bytes("\n")], limit: 4) == [.line(Self.bytes("abcd"))])
    #expect(Self.items([Self.bytes("abcd")], limit: 4) == [.line(Self.bytes("abcd"))])
  }

  // The prototype checked the limit once per read, so a line whose LF came in the read that
  // crossed the limit was still parsed.
  @Test func aLineOverTheLimitIsRefusedWhereverItsNewlineFalls() {
    let expected: [LineFramer.Item] = [.tooLong, .line(Self.bytes("ok"))]
    #expect(Self.items([Self.bytes("abcde\nok\n")], limit: 4) == expected)
    #expect(Self.items([Self.bytes("abc"), Self.bytes("de\nok\n")], limit: 4) == expected)
    #expect(Self.items([Self.bytes("abcde"), Self.bytes("\nok\n")], limit: 4) == expected)
    #expect(Self.items(Self.bytes("abcde\nok\n").map { [$0] }, limit: 4) == expected)
  }

  @Test func aLongLineIsRefusedOnceAsSoonAsItCrossesTheLimit() {
    var framer = LineFramer(limit: 4)
    framer.append(Self.bytes("abcd"))
    #expect(framer.next() == nil)
    framer.append(Self.bytes("e"))
    #expect(framer.next() == .tooLong)
    for _ in 0..<100 {
      framer.append(Self.bytes("xxxxxxxx"))
      #expect(framer.next() == nil)
    }
    framer.append(Self.bytes("x\nnext\n"))
    #expect(framer.next() == .line(Self.bytes("next")))
    #expect(framer.next() == nil)
    #expect(framer.finish() == nil)
  }

  @Test func anOverLongLastLineIsRefusedOnceAtEndOfInput() {
    #expect(Self.items([Self.bytes("abcdefgh")], limit: 4) == [.tooLong])
    #expect(Self.items([Self.bytes("ab"), Self.bytes("cdefgh")], limit: 4) == [.tooLong])
  }

  // An app may pass the largest limit there is to read lines of any length.
  @Test func theLargestLimitReadsEveryLine() {
    let stream = Self.bytes("one\ntwo\nthree")
    let expected: [LineFramer.Item] = [
      .line(Self.bytes("one")), .line(Self.bytes("two")), .line(Self.bytes("three")),
    ]
    #expect(Self.items([stream], limit: .max) == expected)
    #expect(Self.items(stream.map { [$0] }, limit: .max) == expected)
  }

  @Test func aZeroLimitReadsOnlyEmptyLines() {
    #expect(Self.items([Self.bytes("\na\n\n")], limit: 0) == [.line([]), .tooLong, .line([])])
  }

  // The prototype searched the whole buffered line after every read, which is quadratic in a
  // line's length. Here each read resumes where the last search stopped, and a long line's
  // bytes are dropped instead of kept once it is refused.
  @Test func eachByteIsSearchedOnce() {
    var framer = LineFramer(limit: 1 << 20)
    for read in 1...64 {
      framer.append([UInt8](repeating: 0x61, count: 1024))
      #expect(framer.next() == nil)
      #expect(framer.searchedBytes == read * 1024)
    }
    var long = LineFramer(limit: 8)
    long.append([UInt8](repeating: 0x61, count: 9))
    #expect(long.next() == .tooLong)
    for _ in 0..<64 {
      long.append([UInt8](repeating: 0x61, count: 1024))
      #expect(long.next() == nil)
      #expect(long.bufferedBytes == 0)
    }
  }

  @Test func linesAlreadyReturnedDoNotStayBuffered() {
    var framer = LineFramer(limit: 64)
    for _ in 0..<1000 {
      framer.append(Self.bytes("{\"a\":1}\n"))
      #expect(framer.next() == .line(Self.bytes("{\"a\":1}")))
      #expect(framer.bufferedBytes <= 8)
    }
  }
}
