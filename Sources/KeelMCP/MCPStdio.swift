import Foundation
import KeelJSONSchema

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#endif

/// The stdio transport (`spec/jsonrpc/README.md`, Transport): newline-delimited JSON-RPC read
/// from one file descriptor and written to another, one message at a time, in arrival order.
/// It writes nothing but protocol messages, and nothing at all to standard error: an app's own
/// logs go there.
public enum MCPStdio {
  /// The longest line `run` reads unless it is given another limit: 16 MiB, counting every byte
  /// before the LF.
  public static let defaultMaximumLineBytes = 16 << 20

  /// Why `run` returned. An app exits with status 0 for `endOfInput` and `outputClosed`, and
  /// with another status for a failure.
  public enum Outcome: Sendable, Hashable {
    /// The input ended, and every line read was answered.
    case endOfInput
    /// The client closed its end of the output; nothing more was handled.
    case outputClosed
    /// Reading the input failed with this `errno`.
    case readFailed(errno: Int32)
    /// Writing the output failed with this `errno`, other than for a closed output.
    case writeFailed(errno: Int32)
  }

  /// Serves `server` until the input ends or the output is closed: reads lines from `input`,
  /// answers each on `output` as one line of compact JSON before handling the next, and answers
  /// a line longer than `maximumLineBytes` with `line_too_long` without parsing it. Blocks the
  /// calling thread, and waits when either descriptor is non-blocking.
  ///
  /// Sets the process to ignore `SIGPIPE`, so that a write to a closed output fails with
  /// `EPIPE` instead of ending the process. Never throws; how it ended is the outcome.
  public static func run(
    _ server: inout MCPServer, input: Int32 = STDIN_FILENO, output: Int32 = STDOUT_FILENO,
    maximumLineBytes: Int = defaultMaximumLineBytes
  ) -> Outcome {
    _ = signal(SIGPIPE, SIG_IGN)
    var framer = LineFramer(limit: maximumLineBytes)
    var chunk = [UInt8](repeating: 0, count: 64 << 10)
    while true {
      let count = chunk.withUnsafeMutableBytes { read(input, $0.baseAddress, $0.count) }
      if count < 0 {
        let failure = errno
        if failure == EINTR { continue }
        if failure == EAGAIN || failure == EWOULDBLOCK {
          if let failure = wait(for: input, events: POLLIN) { return .readFailed(errno: failure) }
          continue
        }
        return .readFailed(errno: failure)
      }
      if count == 0 {
        if let item = framer.finish(), let outcome = answer(item, &server, output) {
          return outcome
        }
        return .endOfInput
      }
      framer.append(chunk[0..<count])
      while let item = framer.next() {
        if let outcome = answer(item, &server, output) { return outcome }
      }
    }
  }

  // Handles one item and writes its answer; returns an outcome only when writing ended the run.
  private static func answer(_ item: LineFramer.Item, _ server: inout MCPServer, _ output: Int32)
    -> Outcome?
  {
    let message: JSON?
    switch item {
    case .line(let line): message = server.handle(line: line)
    case .tooLong: message = Fault.lineTooLong.answer(id: .null)
    }
    guard let message else { return nil }
    return send(encode(message) + [0x0A], to: output)
  }

  // One message as compact JSON with its members sorted, so the bytes depend on nothing else.
  static func encode(_ message: JSON) -> [UInt8] {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    // Every value the server builds holds finite numbers and nothing else JSON cannot hold.
    return (try? encoder.encode(message)).map { Array($0) } ?? Array("null".utf8)
  }

  // Writes every byte, resuming after an interruption or a partial write.
  private static func send(_ bytes: [UInt8], to output: Int32) -> Outcome? {
    var offset = 0
    while offset < bytes.count {
      let written = bytes[offset...].withUnsafeBytes { write(output, $0.baseAddress, $0.count) }
      if written >= 0 {
        offset += written
        continue
      }
      let failure = errno
      switch failure {
      case EINTR: continue
      case EAGAIN, EWOULDBLOCK:
        if let failure = wait(for: output, events: POLLOUT) { return .writeFailed(errno: failure) }
      case EPIPE: return .outputClosed
      default: return .writeFailed(errno: failure)
      }
    }
    return nil
  }

  // Waits until a non-blocking descriptor is ready; returns the `errno` of a failed wait.
  private static func wait(for descriptor: Int32, events: Int32) -> Int32? {
    var entry = pollfd(fd: descriptor, events: Int16(events), revents: 0)
    while poll(&entry, 1, -1) < 0 {
      let failure = errno
      if failure != EINTR { return failure }
    }
    return nil
  }
}
