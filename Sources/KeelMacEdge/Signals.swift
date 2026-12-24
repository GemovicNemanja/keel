import Darwin

/// The process's signal dispositions, set once at launch before anything opens a connection.
public enum ProcessSignals {
  /// Ignores `SIGPIPE` for the whole process. An app that writes to a socket or pipe whose peer
  /// already closed its end would otherwise end with the signal's default action, where the write
  /// should fail with `EPIPE` and reach the app as an error it can word. Setting the disposition
  /// again is harmless, so a second call changes nothing. Throws nothing.
  public static func ignoreBrokenPipe() {
    signal(SIGPIPE, SIG_IGN)
  }
}
