/// The points at which an atomic write may be killed, named as `spec/files/crash-points.json` names
/// them. `AtomicWriter.write` asks its crash hook at each point it passes.
public enum CrashPoint: String, CaseIterable, Sendable {
  /// The temporary file exists beside the target, before any byte was written to it.
  case afterTemporaryCreated = "atomic_write.after_temporary_created"
  /// The temporary file holds the new bytes, flushed to stable storage.
  case afterTemporarySynced = "atomic_write.after_temporary_synced"
  /// A creation linked the temporary file to the target's name and the temporary name remains.
  case afterLink = "atomic_write.after_link"
  /// The new file is at the target's name, no temporary name is left, and the folder was flushed.
  case afterReplace = "atomic_write.after_replace"
}
