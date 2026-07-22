import Foundation

/// Shared surface for the ava core library.
///
/// Implementation arrives in Phase 2 onward; this file exists so the package builds
/// and the test targets have something to link against.
public enum AvaCore {
    public static let version = "0.0.1-dev"

    /// Where derived state lives. Never inside the vault (Constitution Principle I).
    /// The real resolver, with its outside-the-vault assertion, is T014.
    public static var defaultIndexDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "ava", directoryHint: .isDirectory)
    }
}
