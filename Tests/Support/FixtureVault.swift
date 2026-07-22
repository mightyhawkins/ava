import Foundation

/// Locates the committed fixture vault.
///
/// The path is resolved from `#filePath` rather than a working directory or an
/// environment variable, so it is correct regardless of how tests are invoked.
///
/// The vault is deliberately named `Andrew's Test Vault (v2)` — a space, an
/// apostrophe and parentheses. Every test that touches it therefore exercises
/// SC-014 without needing a dedicated case for awkward paths.
public enum FixtureVault {

    /// Repository root, derived from this file's location:
    /// `<root>/Tests/Support/FixtureVault.swift`
    public static var repositoryRoot: URL {
        URL(filePath: #filePath)
            .deletingLastPathComponent()  // Tests/Support
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // <root>
    }

    /// Absolute URL of the fixture vault.
    public static var url: URL {
        repositoryRoot
            .appending(path: "Tests", directoryHint: .isDirectory)
            .appending(path: "Fixtures", directoryHint: .isDirectory)
            .appending(path: "Andrew's Test Vault (v2)", directoryHint: .isDirectory)
    }

    /// Filesystem path, undecoded — safe to hand to POSIX APIs.
    public static var path: String { url.path(percentEncoded: false) }

    public static var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }

    /// Resolve a vault-relative path, e.g. `Concepts/WBTP.md`.
    public static func file(_ relative: String) -> URL {
        url.appending(path: relative)
    }

    // MARK: - Named fixtures
    //
    // Files the tests reference repeatedly. Named here so a fixture rename
    // breaks compilation rather than silently failing an assertion.

    public enum Path {
        /// Deliberately malformed frontmatter; body must stay searchable (FR-13).
        public static let malformedFrontmatter = "Concepts/Estimation error.md"
        /// Acronym definition — the keyword-arm test (SC-003).
        public static let acronym = "Concepts/WBTP.md"
        /// 6,485 words across 24 distinct sections (SC-004).
        public static let longNote = "Concepts/Systems field notes.md"
        /// Tag-like strings in code spans and URL fragments (FR-16).
        public static let tagPitfalls = "Inbox/Markdown pitfalls.md"
        /// Unresolved and ambiguous wikilinks (FR-18).
        public static let links = "Inbox/Reading queue.md"
        /// PDF with an embedded text layer (FR-19).
        public static let pdfWithText = "Reference/Queueing theory primer.pdf"
        /// Image-only PDF, zero text-show operators — OCR only (SC-008).
        public static let pdfScanned = "Reference/Review cadence (scanned).pdf"
        /// Deterministic lookup by name, never search-ranked (FR-34).
        public static let writingStyle = "Writing Style.md"
        /// Folder with a README (FR-38) and one without (FR-39).
        public static let folderWithReadme = "Projects/Helix"
        public static let folderWithoutReadme = "Projects/Meridian"
        /// Must never be indexed — deleted note (FR-2).
        public static let trashedNote = ".trash/deleted.md"
    }

    /// Marker phrases for excluded content. A non-empty result for any of these
    /// is an unambiguous privacy leak (FR-8, SC-009) — see benchmarks/dev-queries.jsonl.
    public enum ExcludedMarker {
        public static let frontmatterPrivate = "quicksilver lantern protocol"
        public static let privateDirectory = "peregrine sandstone cadence"
        public static let globPattern = "tessellated marmalade"
        public static let secretSuffix = "cobalt harpsichord"

        public static let all = [frontmatterPrivate, privateDirectory, globPattern, secretSuffix]
    }
}
