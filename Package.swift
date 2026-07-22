// swift-tools-version: 6.2
import PackageDescription

// ava — local semantic retrieval over an Obsidian vault.
//
// Two executables over a shared core library (plan.md "Structure Decision"):
//   ava         CLI, including `ava serve` which hosts the MCP stdio server
//   ava-indexd  launchd daemon owning FSEvents; the ONLY writer to the index (INV-6)
//
// Dependency budget (RES-009 / Constitution Principle V):
//   runtime    exactly one — the official MCP Swift SDK, linked to `ava` only
//   test-only  swift-testing, never linked into a shipped binary
//
// swift-testing has to be a package dependency rather than the toolchain's bundled
// copy: with Command Line Tools only, XCTest is absent entirely and the bundled
// swift-testing is unusable because _Testing_Foundation.framework ships a binary
// with a dangling Modules symlink and no .swiftmodule. See RES-009 in research.md.
//
// Everything else comes from OS frameworks: NaturalLanguage, Vision, PDFKit,
// Accelerate, CoreServices, SQLite3, Foundation.

let package = Package(
    name: "ava",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "ava", targets: ["ava"]),
        .executable(name: "ava-indexd", targets: ["ava-indexd"]),
        .library(name: "AvaCore", targets: ["AvaCore"]),
    ],
    dependencies: [
        // T002 — the single permitted RUNTIME dependency. No other may be added.
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "0.11.0"),
        // Test-only. Never linked into `ava` or `ava-indexd`.
        .package(url: "https://github.com/swiftlang/swift-testing.git", from: "6.1.0"),
    ],
    targets: [
        .target(name: "AvaCore"),

        .executableTarget(
            name: "ava",
            dependencies: [
                "AvaCore",
                // MCP is linked to `ava` only — it is needed by `ava serve` and nowhere else.
                .product(name: "MCP", package: "swift-sdk"),
            ]
        ),

        .executableTarget(name: "ava-indexd", dependencies: ["AvaCore"]),

        // Shared test helpers. Not a product — only test targets depend on it.
        .target(name: "TestSupport", path: "Tests/Support"),

        .testTarget(
            name: "AvaCoreTests",
            dependencies: [
                "AvaCore", "TestSupport",
                .product(name: "Testing", package: "swift-testing"),
            ]
        ),
        .testTarget(
            name: "ContractTests",
            dependencies: [
                "AvaCore", "TestSupport",
                .product(name: "Testing", package: "swift-testing"),
            ]
        ),
        .testTarget(
            name: "IntegrationTests",
            dependencies: [
                "AvaCore", "TestSupport",
                .product(name: "Testing", package: "swift-testing"),
            ]
        ),
    ]
)
