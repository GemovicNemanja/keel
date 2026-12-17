import Dispatch
import Foundation
import KeelJSONSchema
import Synchronization
import Testing

@testable import KeelMCP

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#endif

// The stdio loop over real pipes: end of input, a closed output, failed reads and writes, and
// descriptors that do not block (spec/jsonrpc/README.md, Transport).
@Suite struct StdioTests {
  static let ping = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#

  static func pipeEnds() throws -> (read: Int32, write: Int32) {
    var ends: [Int32] = [0, 0]
    guard pipe(&ends) == 0 else { throw Unexpected("pipe failed: errno \(errno)") }
    return (ends[0], ends[1])
  }

  static func feed(_ bytes: [UInt8], into descriptor: Int32) {
    var offset = 0
    while offset < bytes.count {
      let written = bytes[offset...].withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
      if written < 0 {
        if errno == EINTR || errno == EAGAIN { continue }
        return
      }
      offset += written
    }
  }

  static func drain(_ descriptor: Int32) -> [UInt8] {
    var bytes: [UInt8] = []
    var chunk = [UInt8](repeating: 0, count: 1 << 16)
    while true {
      let count = chunk.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
      if count < 0, errno == EINTR || errno == EAGAIN { continue }
      if count <= 0 { return bytes }
      bytes.append(contentsOf: chunk[0..<count])
    }
  }

  static func nonBlocking(_ descriptor: Int32) {
    _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
  }

  // Runs `body` on its own thread; the returned semaphore is signalled when it is done.
  static func onAThread(_ body: @escaping @Sendable () -> Void) -> DispatchSemaphore {
    let done = DispatchSemaphore(value: 0)
    Thread {
      body()
      done.signal()
    }.start()
    return done
  }

  @Test func endOfInputOnAPipeAnswersTheLastLineAndEnds() throws {
    let input = try Self.pipeEnds()
    Self.feed(line(Self.ping + "\n" + Self.ping), into: input.write)
    close(input.write)
    let scratch = try Scratch()
    let (output, path) = scratch.output()
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: input.read, output: output) == .endOfInput)
    close(input.read)
    close(output)
    let written = try Run(
      outcome: .endOfInput, output: [UInt8](Data(contentsOf: URL(fileURLWithPath: path)))
    ).messages()
    #expect(written.count == 2)
    #expect(written.allSatisfy { $0["result"] == .object([:]) })
  }

  // The input stays open, so the run can end only because its output was closed.
  @Test func aClosedOutputEndsTheRunAtOnce() throws {
    let input = try Self.pipeEnds()
    let output = try Self.pipeEnds()
    close(output.read)
    Self.feed(line(Self.ping + "\n" + Self.ping + "\n"), into: input.write)
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: input.read, output: output.write) == .outputClosed)
    close(input.read)
    close(input.write)
    close(output.write)
  }

  @Test func aFailedReadIsReported() throws {
    let scratch = try Scratch()
    let (output, _) = scratch.output()
    defer { close(output) }
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: -1, output: output) == .readFailed(errno: EBADF))
  }

  @Test func aFailedWriteIsReported() throws {
    let scratch = try Scratch()
    let input = try scratch.input(line(Self.ping + "\n"))
    let (writable, path) = scratch.output()
    close(writable)
    let readOnly = open(path, O_RDONLY)
    defer {
      close(input)
      close(readOnly)
    }
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: input, output: readOnly) == .writeFailed(errno: EBADF))
  }

  // The client writes a line in pieces from another thread while the loop reads a descriptor that
  // does not block, so a read may find nothing and the loop waits for more.
  @Test func aNonBlockingInputWaitsForMore() throws {
    let input = try Self.pipeEnds()
    Self.nonBlocking(input.read)
    let message = line(Self.ping + "\n")
    let writer = input.write
    let done = Self.onAThread {
      for byte in message { Self.feed([byte], into: writer) }
      close(writer)
    }
    let scratch = try Scratch()
    let (output, path) = scratch.output()
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: input.read, output: output) == .endOfInput)
    done.wait()
    close(input.read)
    close(output)
    let written = try Run(
      outcome: .endOfInput, output: [UInt8](Data(contentsOf: URL(fileURLWithPath: path)))
    ).messages()
    #expect(written.count == 1)
  }

  // More answers than a pipe holds, to an output that does not block, read by a slower thread.
  @Test func aNonBlockingOutputWaitsUntilTheClientReads() throws {
    let output = try Self.pipeEnds()
    Self.nonBlocking(output.write)
    let reader = output.read
    let received = Received()
    let done = Self.onAThread { received.set(Self.drain(reader)) }
    let scratch = try Scratch()
    let count = 4000
    let input = try scratch.input(
      Array(repeating: line(Self.ping + "\n"), count: count).flatMap { $0 })
    var server = MCPServer(conformance)
    #expect(MCPStdio.run(&server, input: input, output: output.write) == .endOfInput)
    close(output.write)
    done.wait()
    close(input)
    close(reader)
    let written = try Run(outcome: .endOfInput, output: received.get()).messages()
    #expect(written.count == count)
  }

  @Test func aLineOverTheLimitIsNeverParsed() throws {
    let result = try run(line(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"# + "\n"), limit: 39)
    let written = try result.messages()
    #expect(written.count == 1)
    #expect(written.first?["id"] == .null)
    #expect(written.first?["error"]?["message"] == .string(Fault.lineTooLong.message))
  }
}

// Bytes one thread hands to another.
final class Received: Sendable {
  private let bytes = Mutex<[UInt8]>([])

  func set(_ value: [UInt8]) { bytes.withLock { $0 = value } }

  func get() -> [UInt8] { bytes.withLock { $0 } }
}
