import Foundation
import KeelFiles
import Testing

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

// One test at a time: a process started while another test's holder runs may inherit that
// holder's input, which would then never close.
@Suite(.serialized) struct LockTests {
  @Test func aHeldLockIsRefusedUntilItIsReleased() throws {
    let scratch = try Scratch()
    let file = scratch.url("root/folder.lock")
    let first = try FileLock.acquire(at: file)
    #expect(FileManager.default.fileExists(atPath: file.path))
    #expect(try FileLock.attempt(at: file) == nil)
    first.release()
    first.release()
    let second = try #require(try FileLock.attempt(at: file))
    #expect(try FileLock.attempt(at: file) == nil)
    second.release()
    #expect(try FileLock.attempt(at: file) != nil)
  }

  @Test func aLockIsReleasedWhenItGoes() throws {
    let scratch = try Scratch()
    let file = scratch.url("root/folder.lock")
    do {
      let held = try FileLock.acquire(at: file)
      #expect(try FileLock.attempt(at: file) == nil)
      withExtendedLifetime(held) {}
    }
    #expect(try FileLock.attempt(at: file) != nil)
  }

  @Test func aLockFileThatCannotBeOpenedIsReported() throws {
    let scratch = try Scratch()
    #expect(
      caught { () throws(FileError) in
        try FileLock.acquire(at: scratch.url("root/missing/folder.lock"))
      }
        == .system(code: ENOENT))
    #expect(
      caught { () throws(FileError) in
        try FileLock.attempt(at: scratch.url("root/missing/folder.lock"))
      }
        == .system(code: ENOENT))
    try scratch.write("outside/folder.lock", "")
    try scratch.link("root/folder.lock", to: "outside/folder.lock")
    #expect(
      caught { () throws(FileError) in try FileLock.acquire(at: scratch.url("root/folder.lock")) }
        == .system(code: ELOOP))
  }

  /// Writers that each read a counter, add one and write it back lose no increment while the lock
  /// serializes them; each holds its own descriptor, as separate processes do.
  @Test func writersTakingTheLockSerialize() throws {
    let scratch = try Scratch()
    let lock = scratch.url("root/folder.lock")
    let counter = scratch.url("root/counter")
    try scratch.write("root/counter", "0")
    let workers = 8
    let rounds = 25
    DispatchQueue.concurrentPerform(iterations: workers) { _ in
      for _ in 0..<rounds {
        let held = try! FileLock.acquire(at: lock)
        let value = Int(String(decoding: try! Data(contentsOf: counter), as: UTF8.self))!
        try! Data(String(value + 1).utf8).write(to: counter)
        held.release()
      }
    }
    #expect(scratch.text("root/counter") == String(workers * rounds))
  }

  @Test func anotherProcessHoldingTheLockIsWaitedFor() throws {
    let scratch = try Scratch()
    let file = scratch.url("root/folder.lock")
    let other = try Holder(file)
    #expect(try FileLock.attempt(at: file) == nil)
    other.finish()
    let held = try FileLock.acquire(at: file)
    #expect(other.status == 0)
    held.release()
  }

  @Test func anotherProcessIsRefusedWhileThisOneHoldsTheLock() throws {
    let scratch = try Scratch()
    let file = scratch.url("root/folder.lock")
    let held = try FileLock.acquire(at: file)
    #expect(try Holder.attempt(file) == 1)
    held.release()
    #expect(try Holder.attempt(file) == 0)
  }

  @Test func aProcessThatDiesHoldingTheLockReleasesIt() throws {
    let scratch = try Scratch()
    let file = scratch.url("root/folder.lock")
    let other = try Holder(file)
    #expect(try FileLock.attempt(at: file) == nil)
    other.kill()
    #expect(try FileLock.attempt(at: file) != nil)
  }
}

/// A second process that takes the lock with `flock(2)` through Perl, which every platform Keel
/// tests on carries: it says `held` once it has the lock and keeps it until it reads a line.
final class Holder {
  static let script = """
    use Fcntl qw(:flock);
    open(my $f, ">>", $ARGV[0]) or exit 3;
    if ($ARGV[1] eq "attempt") { exit(flock($f, LOCK_EX | LOCK_NB) ? 0 : 1) }
    flock($f, LOCK_EX) or exit 3;
    $| = 1;
    print "held\\n";
    my $line = <STDIN>;
    exit 0;
    """

  let process = Process()
  let input = Pipe()

  /// Starts the process and returns once it holds the lock on `file`.
  init(_ file: URL) throws {
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["perl", "-e", Self.script, file.path, "hold"]
    process.standardInput = input
    process.standardOutput = output
    try process.run()
    let said = output.fileHandleForReading.readData(ofLength: 5)
    #expect(String(decoding: said, as: UTF8.self) == "held\n")
  }

  /// The exit status of a process that asks once for the lock on `file`: 0 when it got it, 1 when
  /// another holder has it.
  static func attempt(_ file: URL) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["perl", "-e", script, file.path, "attempt"]
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
  }

  /// Sends the process a line, so it releases the lock and exits, and waits for it.
  func finish() {
    input.fileHandleForWriting.write(Data("done\n".utf8))
    input.fileHandleForWriting.closeFile()
    process.waitUntilExit()
  }

  /// Kills the process while it holds the lock, and waits for it. `SIGKILL`, because a test
  /// runner may start children with `SIGTERM` blocked.
  func kill() {
    _ = sendSignal(process.processIdentifier, SIGKILL)
    process.waitUntilExit()
  }

  var status: Int32 { process.terminationStatus }

  deinit {
    if process.isRunning { kill() }
  }
}

/// The C `kill`, which `Holder.kill()` shadows.
private func sendSignal(_ process: pid_t, _ signal: Int32) -> Int32 { kill(process, signal) }
