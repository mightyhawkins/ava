import Foundation
import TestSupport
import Testing

/// Phase 1 smoke tests. These verify the harness itself, not product behaviour —
/// if the fixture vault cannot be located, every later test fails for the wrong reason.
@Suite("Fixture harness")
struct FixtureVaultTests {

    @Test("fixture vault is present")
    func vaultExists() {
        #expect(FixtureVault.exists, "fixture vault not found at \(FixtureVault.path)")
    }

    /// SC-014 — the fixture path is deliberately hostile. Assert it stays that way,
    /// so a well-meaning rename cannot quietly remove the coverage.
    @Test("vault path contains a space, an apostrophe and parentheses (SC-014)")
    func pathIsAwkward() {
        let name = FixtureVault.url.lastPathComponent
        #expect(name.contains(" "), "path lost its space: \(name)")
        #expect(name.contains("'"), "path lost its apostrophe: \(name)")
        #expect(name.contains("("), "path lost its parentheses: \(name)")
    }

    @Test("named fixture files all resolve")
    func namedFixturesResolve() throws {
        let required = [
            FixtureVault.Path.malformedFrontmatter,
            FixtureVault.Path.acronym,
            FixtureVault.Path.longNote,
            FixtureVault.Path.tagPitfalls,
            FixtureVault.Path.links,
            FixtureVault.Path.pdfWithText,
            FixtureVault.Path.pdfScanned,
            FixtureVault.Path.writingStyle,
            FixtureVault.Path.trashedNote,
        ]
        for relative in required {
            #expect(
                FileManager.default.fileExists(
                    atPath: FixtureVault.file(relative).path(percentEncoded: false)),
                "missing fixture: \(relative)"
            )
        }
    }
}
