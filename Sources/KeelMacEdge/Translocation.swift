import Darwin
import Foundation

/// Security's App Translocation calls, which the SDK declares in no header: looked up by name in
/// the framework, so a macOS that drops them answers nil instead of failing to load the app.
enum Translocation {
  /// The `bool *` the first call writes its answer to.
  // SAFETY: only ever a pointer to a local `Bool` that outlives the call.
  private typealias Flag = UnsafeMutablePointer<Bool>
  /// The `CFErrorRef *` both calls take.
  // SAFETY: always passed as nil, so the calls write no error object.
  private typealias ErrorOut = UnsafeMutableRawPointer
  /// `Boolean SecTranslocateIsTranslocatedURL(CFURLRef, bool *, CFErrorRef *)`.
  private typealias IsTranslocated = @convention(c) (CFURL, Flag, ErrorOut?) -> UInt8
  /// `CFURLRef SecTranslocateCreateOriginalPathForURL(CFURLRef, CFErrorRef *)`, create rule.
  private typealias CreateOriginal = @convention(c) (CFURL, ErrorOut?) -> Unmanaged<CFURL>?

  private static let framework = "/System/Library/Frameworks/Security.framework/Security"

  /// The folder the bundle at `path` was opened from when App Translocation runs it from
  /// elsewhere; nil when it doesn't, or the calls are missing or answer an error.
  static func original(of path: String) -> String? {
    guard let image = dlopen(framework, RTLD_LAZY | RTLD_LOCAL) else { return nil }
    defer { dlclose(image) }
    guard let isSymbol = dlsym(image, "SecTranslocateIsTranslocatedURL"),
      let createSymbol = dlsym(image, "SecTranslocateCreateOriginalPathForURL")
    else { return nil }
    // SAFETY: the symbols are Security's two calls, whose C signatures the type aliases spell
    // exactly; a function's address is never null and stays valid while the image is open.
    let isTranslocated = unsafeBitCast(isSymbol, to: IsTranslocated.self)
    // SAFETY: as above, for the call that names the original path.
    let createOriginal = unsafeBitCast(createSymbol, to: CreateOriginal.self)
    let url = URL(fileURLWithPath: path, isDirectory: true) as CFURL
    var translocated = false
    guard isTranslocated(url, &translocated, nil) != 0, translocated,
      let original = createOriginal(url, nil)?.takeRetainedValue()
    else { return nil }
    var found = (original as URL).path(percentEncoded: false)
    while found.count > 1, found.hasSuffix("/") { found.removeLast() }
    return found
  }

  /// Whether this macOS still has both calls.
  static func isAvailable() -> Bool {
    guard let image = dlopen(framework, RTLD_LAZY | RTLD_LOCAL) else { return false }
    defer { dlclose(image) }
    return dlsym(image, "SecTranslocateIsTranslocatedURL") != nil
      && dlsym(image, "SecTranslocateCreateOriginalPathForURL") != nil
  }
}
