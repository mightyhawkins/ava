import TestSupport
import Testing

/// Contract tests arrive with the tools they cover, from Phase 3 (User Story 1).
/// See specs/001-vault-retrieval/contracts/mcp-tools.md.
@Suite("Contract tests")
struct ContractPlaceholderTests {
    @Test("test target builds and can reach the fixture harness")
    func targetBuilds() {
        #expect(FixtureVault.exists)
    }
}
