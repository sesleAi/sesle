/// The standard app runs in the macOS sandbox with the microphone as its only right. It copies the text, and
/// the person pastes it. `FULL=1 ./build.sh` makes an unsandboxed app that listens for Option, pastes by itself and
/// learns from edits, and needs a far wider permission for that.
enum Edition {
    #if FULL
    static let full = true
    #else
    static let full = false
    #endif
}
