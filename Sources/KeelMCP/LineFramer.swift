// Splits the bytes read from standard input into lines (spec/jsonrpc/README.md, Transport). Each
// byte is searched for an LF once, however the reads cut the stream, and a line is held to the
// limit whether its LF arrives in the read that crosses the limit or later: the framer never
// buffers more than the limit and one byte of a line before it decides the line is too long.
struct LineFramer {
  enum Item: Equatable {
    // The bytes before an LF, or at end of input the bytes after the last LF.
    case line([UInt8])
    // A line longer than the limit, reported once as soon as the limit is crossed; its bytes up
    // to and including its LF are dropped.
    case tooLong
  }

  let limit: Int
  private var buffer: [UInt8] = []
  // Where the current line starts in the buffer.
  private var start = 0
  // How far the current line has been searched for an LF.
  private var searched = 0
  // The current line is over the limit, and its bytes are dropped up to its LF.
  private var dropping = false

  init(limit: Int) {
    self.limit = max(limit, 0)
  }

  // How many bytes of the current line have been searched, and how many the framer holds: tests
  // read them to show that no byte is searched twice and nothing already handled piles up.
  var searchedBytes: Int { searched - start }
  var bufferedBytes: Int { buffer.count }

  mutating func append(_ bytes: some Collection<UInt8>) {
    buffer.append(contentsOf: bytes)
  }

  // The next whole line or refusal, or nil when the next one needs more bytes.
  mutating func next() -> Item? {
    while true {
      if dropping {
        guard let newline = buffer[searched...].firstIndex(of: 0x0A) else {
          // Nothing buffered belongs to a later line, so none of it is kept.
          buffer.removeAll(keepingCapacity: true)
          (start, searched) = (0, 0)
          return nil
        }
        dropping = false
        (start, searched) = (newline + 1, newline + 1)
        continue
      }
      // An LF past the limit cannot end a line within it, so the search stops there. The limit is
      // added only once the buffer holds more than it, so a limit of `Int.max` cannot overflow.
      let end = buffer.count - start > limit ? start + limit + 1 : buffer.count
      if let newline = buffer[searched..<end].firstIndex(of: 0x0A) {
        let line = Array(buffer[start..<newline])
        (start, searched) = (newline + 1, newline + 1)
        compact()
        return .line(line)
      }
      searched = end
      if end - start > limit {
        dropping = true
        return .tooLong
      }
      compact()
      return nil
    }
  }

  // At end of input: the last line when it has no LF, or nil.
  mutating func finish() -> Item? {
    defer {
      buffer.removeAll()
      (start, searched, dropping) = (0, 0, false)
    }
    guard !dropping, start < buffer.count else { return nil }
    return .line(Array(buffer[start...]))
  }

  // Drops the bytes of lines already returned once they are half the buffer, so each byte moves
  // a bounded number of times.
  private mutating func compact() {
    guard start > 0, start * 2 >= buffer.count else { return }
    buffer.removeSubrange(0..<start)
    searched -= start
    start = 0
  }
}
