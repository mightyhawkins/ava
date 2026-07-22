---

description: "Task list for 001-vault-retrieval"
---

# Tasks: Vault Retrieval

**Input**: Design documents from `/specs/001-vault-retrieval/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md),
[data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md)

**Tests**: **INCLUDED.** Not optional here — the constitution's Quality Gates require vault
immutability and offline operation to be proven *by test rather than by inspection*, and
[quickstart.md](./quickstart.md) defines a validation procedure per success criterion.

**Organization**: Grouped by user story so each is independently implementable and testable.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which user story the task serves (US1–US7)
- Exact file paths in every description

## Path Conventions

Single Swift package at repository root, per [plan.md](./plan.md#source-code-repository-root):
`Sources/AvaCore/`, `Sources/ava/`, `Sources/ava-indexd/`, `Tests/`.

Fixture vault (already committed): `Tests/Fixtures/Andrew's Test Vault (v2)/`
Regression harness (already committed): `benchmarks/dev-queries.jsonl`

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Package skeleton and toolchain.

- [X] T001 Create `Package.swift` at repo root declaring swift-tools-version 6.2, macOS 26 platform, library target `AvaCore`, executable targets `ava` (CLI, including `ava serve`) and `ava-indexd` (daemon), and test targets `AvaCoreTests`, `ContractTests`, `IntegrationTests`
- [X] T002 Add the single **runtime** dependency `https://github.com/modelcontextprotocol/swift-sdk` from 0.11.0 to `Package.swift`, linked to the `ava` target only, plus the **test-only** dependency `https://github.com/swiftlang/swift-testing` from 6.1.0 — CLT ships no usable test framework (RES-009 amendment; no further *runtime* package may be added without amending RES-009)
- [X] T003 [P] Create the source directory skeleton `Sources/AvaCore/{Vault,Parse,Chunk,Embed,Index,Search,Navigate,Health}/` with a `.gitkeep` in each
- [X] T004 [P] Add `.swift-format` at repo root and a `make format` / `make lint` target in `Makefile`
- [X] T005 [P] Create `Tests/Support/FixtureVault.swift` exposing the fixture vault path, resolved via `#filePath` so the space, apostrophe and parentheses in `Andrew's Test Vault (v2)` are exercised by every test that uses it (SC-014)
- [X] T006 Verify `swift build` and `swift test` both succeed with Command Line Tools only (no full Xcode), and record the confirmation in `docs/runbook.md`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The constitutional guarantees and shared infrastructure every story depends on.

**⚠️ CRITICAL**: No user story work may begin until this phase completes. T007–T010 encode
non-negotiable principles and must land before any code touches the vault.

### Vault safety — Principle I (do these first)

- [ ] T007 Implement `Sources/AvaCore/Vault/VaultReader.swift` as the **only** type permitted to open vault paths, opening every handle `O_RDONLY` and exposing read/enumerate operations only — no create, write, move, or delete API may exist on it
- [ ] T008 Implement `Sources/AvaCore/Vault/PathSafety.swift` handling vault-relative path normalisation, POSIX separator canonicalisation, and symlink resolution that rejects any path escaping the vault root (INV-5)
- [ ] T009 Write the **source-guard test** in `Tests/AvaCoreTests/VaultWriteGuardTests.swift` that scans `Sources/` for filesystem write APIs (`FileManager.create*`, `removeItem`, `moveItem`, `write(to:`, `FileHandle(forWriting`, `O_WRONLY`, `O_RDWR`) and fails if any appears in a file that also references vault paths outside `VaultReader.swift` (Principle I — capability must not exist, not merely go unused)
- [ ] T010 Write the **asset-request guard test** in `Tests/AvaCoreTests/NetworkGuardTests.swift` asserting `requestEmbeddingAssets` appears in exactly one file, and that file belongs to the `ava setup` path (Principle III / RES-003 — runtime must never request assets)

### Storage

- [ ] T011 Implement `Sources/AvaCore/Index/Database.swift` — a thin `import SQLite3` wrapper with prepared-statement caching, transactions, typed binding, and error mapping (RES-006; no GRDB, per RES-009)
- [ ] T012 Implement `Sources/AvaCore/Index/Schema.swift` with the DDL from [data-model.md](./data-model.md): `document`, `chunk`, `embedding`, `chunk_fts` (FTS5 external-content), `tag`, `document_tag`, `link`, `folder`, `quality_issue`, `index_meta`, plus indexes and the `CHECK (token_count <= 256)` constraint
- [ ] T013 [P] Write `Tests/AvaCoreTests/SchemaTests.swift` verifying the schema applies cleanly, FTS5 is available in the system SQLite, and the `token_count <= 256` CHECK rejects an oversized chunk (INV-4)
- [ ] T014 Implement `Sources/AvaCore/Index/IndexPaths.swift` resolving the derived store to `~/Library/Application Support/ava/index.sqlite` and asserting at runtime that the resolved path is **outside** the configured vault root (Principle I)

### Shared services

- [ ] T015 [P] Implement `Sources/AvaCore/Config.swift` loading `~/.config/ava/config.toml` (vault path, writing-style path, response budget, embedding precision) with typed defaults and a clear missing-config error (feeds `ava doctor` exit 10)
- [ ] T016 [P] Implement `Sources/AvaCore/Logging.swift` with a redaction barrier that makes it impossible to log note content — accepts paths, counts and enum reasons only (NFR-10)
- [ ] T017 [P] Write `Tests/AvaCoreTests/LoggingRedactionTests.swift` asserting the logging API cannot accept free-form note text and that quality-issue details never carry file content (NFR-10)
- [ ] T018 Define `Sources/AvaCore/Embed/EmbeddingProvider.swift` protocol (`embed([String]) -> [[Float]]`, `dimension`, `maxTokens`, `identifier`) and `SemanticCapability` enum (`contextual` / `sentence` / `none`)
- [ ] T019 Implement `Sources/AvaCore/Embed/CapabilityLadder.swift` selecting the provider at startup: `NLContextualEmbedding` if `hasAvailableAssets`, else `NLEmbedding.sentenceEmbedding`, else `none` — **reading** availability only, never requesting assets (RES-002, RES-003, FR-51)
- [ ] T020 Define `Sources/AvaCore/Index/ExclusionPolicy.swift` protocol with a permissive `AllowAll` default implementation, so the indexer has the exclusion hook point from the start and US2 can supply the real rules without restructuring (INV-1)
- [ ] T021 Implement `Sources/AvaCore/Vault/BuiltInExclusions.swift` excluding Obsidian working directories and version-control metadata — `.obsidian/`, `.trash/`, `.git/`, and dot-directories at the vault root — applied during discovery ahead of any user pattern and **not** user-configurable (FR-2)
- [ ] T022 [P] Write `Tests/AvaCoreTests/BuiltInExclusionTests.swift` asserting `.trash/deleted.md` is never indexed and never returned — a deleted note resurfacing in search is the specific failure this prevents — and that `.obsidian/app.json` and any `.git/` content are equally absent (FR-2)
- [ ] T023 [P] Implement `Sources/AvaCore/Index/ContentHash.swift` providing stable content hashing for documents and chunks (drives FR-4 rename detection and FR-45 partial reprocessing)
- [ ] T024 [P] Write `Tests/Support/VaultFixtureHarness.swift` that copies the fixture vault to a temporary directory, initialises it as a git repo, and exposes helpers to create/edit/rename/delete files and assert `git status --porcelain` is empty (foundation for SC-010)

**Checkpoint**: Vault is provably read-only, schema applies, capability ladder resolves. User stories may begin.

---

## Phase 3: User Story 1 — Find knowledge by meaning (Priority: P1) 🎯 MVP

**Goal**: A natural-language query returns the specific relevant passages, grouped by note with
metadata, fusing semantic and keyword matching.

**Independent Test**: Point at the fixture vault, build an index once by hand, run
`benchmarks/dev-queries.jsonl`. No freshness, navigation, PDF, or diagnostic capability required.

### Tests for User Story 1 ⚠️

> Write these first and confirm they fail before implementing.

- [ ] T025 [P] [US1] Write `Tests/ContractTests/SearchToolContractTests.swift` covering the `ava_search` contract in [contracts/mcp-tools.md](./contracts/mcp-tools.md): envelope shape, empty result as success (FR-36), `max_bytes` truncation with honest `omitted_count` (FR-35), and `degraded` reporting (FR-51)
- [ ] T026 [P] [US1] Write `Tests/AvaCoreTests/ChunkerTests.swift` asserting every emitted chunk is ≤256 tokens (INV-4), chunks never cross a heading boundary, overlap is applied, and `text_hash` is stable across unrelated edits elsewhere in the document
- [ ] T027 [P] [US1] Write `Tests/IntegrationTests/SemanticRecallTests.swift` running the 18 `semantic-paraphrase` rows of `benchmarks/dev-queries.jsonl` and reporting top-5 recall — **assert regression against a committed baseline, not an absolute 80% bar** (that bar belongs to SC-002 and real pairs only)
- [ ] T028 [P] [US1] Write `Tests/IntegrationTests/ExactTermTests.swift` running dev-query `Q18` (`WBTP`) and asserting the defining note ranks first, proving the keyword arm survives alongside semantics (SC-003)
- [ ] T029 [P] [US1] Write `Tests/AvaCoreTests/VectorStoreTests.swift` asserting float16 round-trip preserves ranking order versus float32 within 1e-4, and that tiled scanning returns identical results to a single-tile scan (RES-005)

### Implementation for User Story 1

- [ ] T030 [P] [US1] Implement `Sources/AvaCore/Parse/MarkdownParser.swift` extracting YAML frontmatter, heading hierarchy, and body text with byte offsets preserved, **retaining every unrecognised frontmatter key verbatim in `frontmatter_json`** rather than dropping it (FR-10)
- [ ] T031 [US1] Extend `MarkdownParser` to tolerate malformed frontmatter: index the body regardless, set `frontmatter_ok = 0`, and record a `quality_issue` (FR-13; dev-query `Q19` depends on this) in `Sources/AvaCore/Parse/MarkdownParser.swift`
- [ ] T032 [P] [US1] Implement metadata inference in `Sources/AvaCore/Parse/MetadataInference.swift` — title from frontmatter, else first H1, else filename; dates from frontmatter, else filesystem (FR-12)
- [ ] T033 [US1] Implement `Sources/AvaCore/Chunk/Chunker.swift` — heading-aware segmentation targeting 180–220 tokens, hard-capped at 256, ~15% overlap, emitting `byte_start`/`byte_end`/`heading_path`/`text_hash` (RES-004)
- [ ] T034 [P] [US1] Implement `Sources/AvaCore/Embed/ContextualEmbedder.swift` wrapping `NLContextualEmbedding` with mean-pooling over token vectors and L2 normalisation (RES-002)
- [ ] T035 [P] [US1] Implement `Sources/AvaCore/Embed/SentenceEmbedder.swift` wrapping `NLEmbedding.sentenceEmbedding` with L2 normalisation, as ladder rung 2
- [ ] T036 [US1] Implement `Sources/AvaCore/Embed/EmbedderPool.swift` — one model instance per worker, pool sized to `activeProcessorCount`, dispatching batches concurrently (RES-012)
- [ ] T037 [US1] Implement `Sources/AvaCore/Search/VectorStore.swift` — float16 resident matrix, 8,192-vector tiled `vImageConvert_Planar16FtoPlanarF` → `cblas_sgemv` scan, `vDSP_maxvi` top-k (RES-005)
- [ ] T038 [P] [US1] Implement `Sources/AvaCore/Search/KeywordSearch.swift` — FTS5 `MATCH` with `bm25()` ranking and query escaping that survives punctuation and apostrophes
- [ ] T039 [US1] Implement `Sources/AvaCore/Search/RankFusion.swift` — Reciprocal Rank Fusion, `k = 60`, over dense, keyword, and (later) tag ranked lists; fusion over a single list must reduce to that list unchanged (RES-007, FR-51)
- [ ] T040 [P] [US1] Implement `Sources/AvaCore/Search/ResponseBudget.swift` enforcing `max_bytes`, truncating at passage boundaries, and reporting `omitted_count` and `budget_note` (FR-35)
- [ ] T041 [US1] Implement `Sources/AvaCore/Index/Indexer.swift` for the full-index path: discover Markdown files via `VaultReader`, parse, chunk, embed new hashes, upsert document/chunks/FTS in one transaction per document, and **skip non-Markdown/non-PDF files silently — never erroring, never recording a quality issue** (C1; the fixture holds `notes.txt`, `diagram.png`, `data.csv` for exactly this) (FR-1, C1, data-model lifecycle; SC-012 depends on the per-document transaction boundary)
- [ ] T042 [US1] Implement `Sources/AvaCore/Search/SearchService.swift` composing the two arms, applying `doc_type`/`status`/`path_prefix`/date filters (FR-29), grouping passages by note with metadata (FR-26), and setting `matched_via`
- [ ] T043 [US1] Implement `Sources/ava/Commands/ServeCommand.swift` — the `ava serve` MCP stdio server via `StdioTransport`, registering `ava_search` with the input schema and tool description from [contracts/mcp-tools.md](./contracts/mcp-tools.md)
- [ ] T044 [US1] Implement `Sources/ava/Commands/SetupCommand.swift` — validate and persist vault path, write `~/.config/ava/config.toml`, and check `hasAvailableAssets`, prompting before requesting them and stating that this step alone needs network (RES-003)
- [ ] T045 [US1] Implement `Sources/ava/Commands/SearchCommand.swift` with `--json` and `--explain`, where `--explain` prints both input ranked lists and the RRF arithmetic (the tool for diagnosing rank placement and for tuning against SC-002 later)
- [ ] T046 [US1] Implement `Sources/ava/Commands/BenchCommand.swift` — load a JSONL pair file, honour `expect.mode` of `any_of` / `all_of` / `empty`, report per-probe and overall recall, and exit non-zero on regression against a stored baseline
- [ ] T047 [US1] Create `benchmarks/baseline.json` recording the first measured dev-query scores, so T027 has something to regress against
- [ ] T048 [P] [US1] Implement `Sources/AvaCore/Search/Reranker.swift` — protocol plus `NoOpReranker`, gated on `SystemLanguageModel.default.availability`, shipped disabled (RES-008; do **not** implement the FoundationModels path)
- [ ] T049 [US1] Wire `ava_search` degraded reporting end to end: force capability to `none` and assert keyword-only results still return with `degraded.semantic_available = false` in `Sources/AvaCore/Search/SearchService.swift` (FR-51)
- [ ] T050 [US1] Run `swift test --filter US1` and `ava bench --pairs benchmarks/dev-queries.jsonl --vault "Tests/Fixtures/Andrew's Test Vault (v2)"`; record the baseline number in `benchmarks/baseline.json`

**Checkpoint**: Semantic + keyword search works against a hand-built index. MVP reached.

---

## Phase 4: User Story 2 — Nothing private ever surfaces (Priority: P1)

**Goal**: Excluded content is never indexed, never stored, never returned, and its existence is
never disclosed.

**Independent Test**: Run dev-queries `N01`–`N04` and inspect the SQLite file directly.

### Tests for User Story 2 ⚠️

- [ ] T051 [P] [US2] Write `Tests/IntegrationTests/ExclusionTests.swift` running dev-queries `N01`–`N04` and asserting **zero** results for each marker phrase (`quicksilver lantern protocol`, `peregrine sandstone cadence`, `tessellated marmalade`, `cobalt harpsichord`)
- [ ] T052 [P] [US2] Write `Tests/IntegrationTests/DerivedStoreLeakTests.swift` querying the SQLite file directly for excluded content, titles, **and paths** — query-time filtering alone must fail this test (INV-1, SC-009)
- [ ] T053 [P] [US2] Write `Tests/ContractTests/NonDisclosureTests.swift` diffing full tool responses between a vault where a note is excluded and one where it never existed, asserting the responses are byte-identical — no count, no path, no "withheld" notice (FR-8)

### Implementation for User Story 2

- [ ] T054 [US2] Implement `Sources/AvaCore/Vault/ExclusionRules.swift` parsing gitignore-style patterns from `.avaignore` at the vault root — directory prefixes, `*` globs, and `**/*.suffix` forms, all four of which the fixture vault exercises (FR-6)
- [ ] T055 [US2] Extend `ExclusionRules` to honour a frontmatter privacy flag, evaluated during parse and **before** any insert in `Sources/AvaCore/Vault/ExclusionRules.swift` (FR-7, INV-1)
- [ ] T056 [US2] Replace the `AllowAll` policy in `Indexer` with the real `ExclusionRules`, applying it at discovery and again after frontmatter parse, so an excluded document never reaches an insert statement in `Sources/AvaCore/Index/Indexer.swift` (INV-1)
- [ ] T057 [US2] Implement purge-on-exclusion in `Sources/AvaCore/Index/Purge.swift` — when rules change, `DELETE` all matching documents and cascade chunks, tags, links, then sweep orphaned embeddings (FR-9)
- [ ] T058 [US2] Ensure no table records excluded paths: assert by code review checklist item in `Purge.swift` and by T052 that there is no excluded-path table or tombstone (INV-1 — recording exclusions would itself disclose existence)
- [ ] T059 [US2] Audit every `quality_issue` insertion path so excluded documents produce **no** quality issues, since a reported issue would disclose the file's existence (FR-8, FR-49 interaction) in `Sources/AvaCore/Index/Indexer.swift`
- [ ] T060 [US2] Run `swift test --filter Exclusion` plus `ava bench` negative rows and confirm all four return empty in `Tests/IntegrationTests/ExclusionTests.swift`

**Checkpoint**: The system can be pointed at a real vault. US1 + US2 together are the shippable core.

---

## Phase 5: User Story 3 — The index keeps itself current (Priority: P2)

**Goal**: Saves, renames, deletions and bulk out-of-editor changes are reflected without user action.

**Independent Test**: Exercise the file lifecycle against a running daemon, measuring both
time-to-searchable and processing volume.

### Tests for User Story 3 ⚠️

- [ ] T061 [P] [US3] Write `Tests/IntegrationTests/FreshnessTests.swift` — save a note, assert it is returned by semantic search within 5 s with nothing restarted (SC-001)
- [ ] T062 [P] [US3] Write `Tests/IntegrationTests/PartialReprocessingTests.swift` — edit one paragraph of `Concepts/Systems field notes.md` (6,485 words, 24 distinct sections) and assert ≤3 chunks are re-embedded (SC-004, FR-45)
- [ ] T063 [P] [US3] Write `Tests/IntegrationTests/DebounceTests.swift` simulating 60 s of continuous typing and asserting **≤5** indexing cycles occur (SC-005, FR-44)
- [ ] T064 [P] [US3] Write `Tests/IntegrationTests/RenameTests.swift` asserting a rename preserves indexed content, creates no duplicate, and triggers **zero** re-embedding (FR-4)
- [ ] T065 [P] [US3] Write `Tests/IntegrationTests/RebuildEquivalenceTests.swift` comparing search results from an incrementally maintained index against a discarded-and-rebuilt one (SC-007, INV-3)
- [ ] T066 [P] [US3] Write `Tests/IntegrationTests/InterruptToleranceTests.swift` killing indexing mid-run and asserting the index is consistent and usable, and that a resumed run completes (SC-012)
- [ ] T067 [P] [US3] Write `Tests/IntegrationTests/VaultImmutabilityTests.swift` — full create/edit/rename/delete cycle against the git-initialised fixture harness, asserting `git status --porcelain` is empty (**SC-010, Principle I**)

### Implementation for User Story 3

- [ ] T068 [US3] Implement `Sources/AvaCore/Index/FileWatcher.swift` wrapping FSEvents on the vault root, persisting `FSEventStreamEventId` to `index_meta.fsevents_last_id` after each processed batch
- [ ] T069 [US3] Implement replay-on-start in `FileWatcher` using the persisted event ID, so changes made while the daemon was stopped — a git pull, a checkout, a bulk move — are reconciled with no user action in `Sources/AvaCore/Index/FileWatcher.swift` (FR-46)
- [ ] T070 [US3] Implement `Sources/AvaCore/Index/Debouncer.swift` collapsing bursts with a ~2 s quiet period, sized to fit inside NFR-2's 5 s budget (FR-44)
- [ ] T071 [US3] Implement `Sources/AvaCore/Index/Reconciler.swift` — startup and hourly full scan comparing `(path, size, mtime, content_hash)` against the index, as a backstop for coalesced or dropped events
- [ ] T072 [US3] Implement rename detection in `Indexer` — a new path whose `content_hash` matches a vanished path updates `document.path` in place, leaving chunks and embeddings untouched in `Sources/AvaCore/Index/Indexer.swift` (FR-4)
- [ ] T073 [US3] Implement chunk-hash diffing in `Indexer` — re-chunk the changed document, match against existing rows by `text_hash`, embed only genuinely new hashes in `Sources/AvaCore/Index/Indexer.swift` (FR-45)
- [ ] T074 [US3] Implement deletion handling with cascade to chunks/tags/links plus a periodic orphaned-embedding sweep (embeddings are keyed by `text_hash` and may be shared, so they must not cascade) in `Sources/AvaCore/Index/Indexer.swift`
- [ ] T075 [US3] Implement `Sources/ava-indexd/main.swift` — long-running daemon owning the watcher, debouncer and reconciler, and the sole writer to the index (INV-6)
- [ ] T076 [US3] Create `Sources/ava/Resources/com.ava.indexd.plist` launchd LaunchAgent template and install it from `ava setup`, so indexing continues whether or not Claude Code runs (FR-43)
- [ ] T077 [US3] Implement `Sources/ava/Commands/ReindexCommand.swift` with incremental default and `--full`, printing progress and ETA, interruptible at any point, with retrieval remaining available throughout (FR-47, NFR-8)

**Checkpoint**: The index maintains itself. This is the point the system becomes infrastructure rather than a tool.

---

## Phase 6: User Story 4 — Orient before reading (Priority: P2)

**Goal**: Claude Code can ask what a folder is for and what it contains, before reading any note.

**Independent Test**: Give Claude Code only the navigation tools, withhold note bodies, ask it to
identify the correct folder for a task.

### Tests for User Story 4 ⚠️

- [ ] T078 [P] [US4] Write `Tests/ContractTests/FolderToolContractTests.swift` asserting `ava_folder` returns `source: "readme"` for `Projects/Helix` and `source: "derived"` for `Projects/Meridian`, which has no README, and never returns empty for a real folder (FR-38, FR-39)
- [ ] T079 [P] [US4] Write `Tests/ContractTests/VaultMapContractTests.swift` asserting `ava_vault_map` respects `max_depth` and `max_bytes` and reports truncation (FR-40)
- [ ] T080 [P] [US4] Write `Tests/IntegrationTests/ReadmeRankingTests.swift` asserting the two FR-41 clauses: **zero** READMEs when ≥1 non-README matches, and READMEs returned flagged `is_readme` when they are the only match

### Implementation for User Story 4

- [ ] T081 [P] [US4] Implement `Sources/AvaCore/Navigate/FolderIndex.swift` populating the `folder` table with `readme_document_id`, `child_count`, `note_count` during indexing
- [ ] T082 [US4] Implement README detection and `document.is_readme` marking in `Indexer`, treating folder READMEs as the only source of structural knowledge in `Sources/AvaCore/Index/Indexer.swift` (FR-37, C3)
- [ ] T083 [US4] Implement the derived-summary fallback in `FolderIndex` for folders with no README — synthesise purpose from actual contents so the call never dead-ends in `Sources/AvaCore/Navigate/FolderIndex.swift` (FR-39)
- [ ] T084 [US4] Implement README exclusion in `SearchService`: exclude when `include_readmes` is false and any non-README matches; return flagged when they are the only match (FR-41, spec US4 scenarios 5–6) in `Sources/AvaCore/Search/SearchService.swift`
- [ ] T085 [US4] Register `ava_folder` and `ava_vault_map` in `Sources/ava/Commands/ServeCommand.swift` with contract-accurate schemas and descriptions
- [ ] T086 [US4] Verify SC-006 manually: with note-body reading withheld, confirm Claude Code selects the correct folder using only the two navigation tools, and record the transcript in `docs/runbook.md`

**Checkpoint**: The vault is explorable, not just searchable.

---

## Phase 7: User Story 5 — PDFs are first-class (Priority: P2)

**Goal**: Reference PDFs, including scanned ones with no text layer, are searchable alongside notes.

**Independent Test**: Index `Tests/Fixtures/Andrew's Test Vault (v2)/Reference/` — four PDFs
covering text layer, no text layer, corrupt and unreadable — and query for content inside them.

### Tests for User Story 5 ⚠️

- [ ] T087 [P] [US5] Write `Tests/IntegrationTests/PDFTextLayerTests.swift` running dev-query `Q33` (`bramblewick aqueduct theorem`) against `Reference/Queueing theory primer.pdf` (FR-19)
- [ ] T088 [P] [US5] Write `Tests/IntegrationTests/PDFOCRTests.swift` running dev-query `Q34` (`cinnabar zephyr manuscript`) against `Reference/Review cadence (scanned).pdf`, whose phrase exists only as pixels — verified 0 text-show operators (**SC-008**, FR-20)
- [ ] T089 [P] [US5] Write `Tests/IntegrationTests/PDFFailureTests.swift` asserting `Corrupt scan.pdf` and `Unreadable draft.pdf` produce `quality_issue` rows and are skipped **without failing the indexing run** (FR-22)

### Implementation for User Story 5

- [ ] T090 [P] [US5] Implement `Sources/AvaCore/Parse/PDFExtractor.swift` extracting embedded text per page via PDFKit (FR-19)
- [ ] T091 [US5] Implement the Vision OCR fallback in `PDFExtractor` for pages yielding little or no text, using `VNRecognizeTextRequest` at `.accurate` in `Sources/AvaCore/Parse/PDFExtractor.swift` (FR-20)
- [ ] T092 [US5] Implement OCR result caching keyed by page content hash in `Sources/AvaCore/Parse/OCRCache.swift` — measured at ~1 s per page, so re-OCR on every rebuild would dominate the NFR-3 budget (RES-013)
- [ ] T093 [US5] Schedule OCR at lower priority than Markdown indexing in `Indexer`, so a saved note never queues behind a bulk PDF import in `Sources/AvaCore/Index/Indexer.swift` (RES-013, NFR-2)
- [ ] T094 [US5] Implement companion-note metadata association in `Indexer` — a Markdown note beside a PDF applies its frontmatter and tags to the PDF, while the PDF remains independently indexable without one in `Sources/AvaCore/Index/Indexer.swift` (FR-21)
- [ ] T095 [US5] Implement unreadable-PDF handling — encrypted, corrupt, or unrecognisable files become `quality_issue` rows and are skipped in `Sources/AvaCore/Parse/PDFExtractor.swift` (FR-22)
- [ ] T096 [US5] Record OCR throughput against the fixture PDFs in `docs/runbook.md` and confirm the RES-013 priority decision still holds at that measured rate

**Checkpoint**: The reference library is reachable.

---

## Phase 8: User Story 6 — Navigate by metadata, tags, and links (Priority: P3)

**Goal**: Filters, tag discovery, backlinks, direct retrieval by path, and deterministic Writing
Style lookup.

**Independent Test**: Against the fixture vault with known tags, types and links, exercise each
operation and verify the returned set exactly.

### Tests for User Story 6 ⚠️

- [ ] T097 [P] [US6] Write `Tests/AvaCoreTests/TagExtractorTests.swift` asserting **no** tags are produced from headings, fenced or inline code, or URL fragments in `Inbox/Markdown pitfalls.md`, and that `#meta/real-tag` is (FR-16)
- [ ] T098 [P] [US6] Write `Tests/AvaCoreTests/TagHierarchyTests.swift` asserting a filter on `idea` matches `idea/product`, and that frontmatter and inline tags merge into one set (FR-15, FR-17)
- [ ] T099 [P] [US6] Write `Tests/AvaCoreTests/LinkExtractorTests.swift` asserting `Inbox/Reading queue.md` yields one resolved link, one `unresolved`, and one `ambiguous` (the `Roadmap` basename exists under both Helix and Meridian) — none silently dropped (FR-18)
- [ ] T100 [P] [US6] Write `Tests/ContractTests/MetadataToolContractTests.swift` covering `ava_list_tags`, `ava_notes_by_tag`, `ava_backlinks`, `ava_get_note`, and `ava_writing_style`
- [ ] T101 [P] [US6] Write `Tests/IntegrationTests/DuplicateContentTests.swift` asserting the identical note at `Archive/Retention curve analysis.md` and `Inbox/Retention curve analysis.md` is returned as **two distinct results**, not deduplicated (FR-5)

### Implementation for User Story 6

- [ ] T102 [P] [US6] Implement `Sources/AvaCore/Parse/TagExtractor.swift` masking fenced and inline code spans before scanning, treating `#` after non-whitespace as a URL fragment and `# ` at line start as a heading (FR-16)
- [ ] T103 [US6] Implement tag merging and hierarchy storage — full names in `tag`, `source` in `document_tag`, prefix matching via `GLOB name || '/*'` at query time with no closure table in `Sources/AvaCore/Parse/TagExtractor.swift` (FR-15, FR-17)
- [ ] T104 [P] [US6] Implement `Sources/AvaCore/Parse/TypeVocabulary.swift` loading the controlled `type` vocabulary from `~/.config/ava/config.toml`, so the user extends it without a code change and without the vault ever being written to (FR-11, spec Assumption 4)
- [ ] T105 [P] [US6] Write `Tests/AvaCoreTests/TypeVocabularyTests.swift` asserting an unrecognised or missing `type` degrades gracefully — the note still indexes, stays searchable, and yields at most a `quality_issue` rather than an error — and that adding a value to config makes it valid with no code change (FR-11, FR-14)
- [ ] T106 [P] [US6] Implement `Sources/AvaCore/Parse/LinkExtractor.swift` for wiki and local Markdown links, recording `resolved` / `unresolved` / `ambiguous` and never dropping a link (FR-18)
- [ ] T107 [US6] Implement ambiguity detection without path-convention tie-breaking — a bare wiki name matching several files is recorded as ambiguous rather than guessed (FR-18, C3/Principle VI) in `Sources/AvaCore/Parse/LinkExtractor.swift`
- [ ] T108 [P] [US6] Implement `ava_list_tags` with usage counts and child counts in `Sources/AvaCore/Navigate/TagVocabulary.swift` (FR-30)
- [ ] T109 [P] [US6] Implement `ava_notes_by_tag` with `include_descendants` in `SearchService` in `Sources/AvaCore/Search/SearchService.swift` (FR-31)
- [ ] T110 [P] [US6] Implement `ava_backlinks` using the index on `link.target_document_id`, returning a context snippet per referencing note in `Sources/AvaCore/Navigate/Backlinks.swift` (FR-32)
- [ ] T111 [P] [US6] Implement `ava_get_note` returning full content, metadata and outbound links by path, with budget-aware truncation in `Sources/AvaCore/Navigate/NoteFetch.swift` (FR-33, FR-35)
- [ ] T112 [US6] Implement `ava_writing_style` as a deterministic lookup by configured name — never search-ranked — returning a non-fatal `configured: false` when absent in `Sources/AvaCore/Navigate/WritingStyle.swift` (FR-34)
- [ ] T113 [US6] Add `tags` as a hard filter and `tags_boost` as a third RRF ranked list in `RankFusion`, so an imperfect tag guess reorders rather than empties in `Sources/AvaCore/Search/RankFusion.swift` (FR-27, FR-28)
- [ ] T114 [US6] Register all five metadata tools in `Sources/ava/Commands/ServeCommand.swift` with contract-accurate schemas

**Checkpoint**: The vault's own structure is usable, not just its prose.

---

## Phase 9: User Story 7 — Diagnose and trust the system (Priority: P3)

**Goal**: Health, content-quality visibility, and independent diagnosis.

**Independent Test**: Induce each of the four failure conditions deliberately and confirm
`ava doctor` identifies each distinctly.

### Tests for User Story 7 ⚠️

- [ ] T115 [P] [US7] Write `Tests/IntegrationTests/DoctorTests.swift` inducing all four SC-013 conditions — missing config, unreadable vault, unavailable semantic capability, stopped daemon — and asserting exit codes 10, 11, 12, 13 respectively, with **all** failures reported rather than exiting at the first
- [ ] T116 [P] [US7] Write `Tests/ContractTests/HealthToolContractTests.swift` covering `ava_health` and `ava_quality_report` field shapes
- [ ] T117 [P] [US7] Write `Tests/IntegrationTests/AvailabilityDuringRebuildTests.swift` asserting every tool answers while a full rebuild runs (NFR-8, SC-018)
- [ ] T118 [P] [US7] Write `Tests/IntegrationTests/QualityReportTests.swift` asserting the fixture vault's deliberate defects surface — malformed frontmatter in `Concepts/Estimation error.md`, two unreadable PDFs, and the unresolved and ambiguous links from `Inbox/Reading queue.md` (FR-49)

### Implementation for User Story 7

- [ ] T119 [P] [US7] Implement `Sources/AvaCore/Health/HealthReporter.swift` producing the FR-48 fields: running, last vault check, documents and chunks indexed, active semantic capability, assets available, last full rebuild, index size, queue depth
- [ ] T120 [P] [US7] Implement `Sources/AvaCore/Health/QualityReporter.swift` aggregating `quality_issue` by kind, with details that describe the problem **without quoting note content** (FR-49, NFR-10)
- [ ] T121 [US7] Implement `Sources/ava/Commands/StatusCommand.swift` rendering health in the human-readable form from [contracts/cli.md](./contracts/cli.md)
- [ ] T122 [US7] Implement `Sources/ava/Commands/DoctorCommand.swift` running all checks, reporting every failure, and returning the specific exit code and remedy per condition (SC-013)
- [ ] T123 [US7] Ensure `ava doctor` and `ava search` operate with the daemon stopped, reading the index directly (FR-50, INV-6 read-only opener) in `Sources/ava/Commands/DoctorCommand.swift`
- [ ] T124 [P] [US7] Implement `Sources/ava/Commands/QualityCommand.swift` as the human-readable quality report (FR-49)
- [ ] T125 [P] [US7] Register `ava_health` and `ava_quality_report` in `Sources/ava/Commands/ServeCommand.swift`
- [ ] T126 [US7] Implement `Sources/ava/Commands/UninstallCommand.swift` removing LaunchAgent, index and config, printing the vault path and stating explicitly that nothing in it was written or removed (NFR-11)
- [ ] T127 [US7] Implement graceful mid-session capability loss — if the embedding provider fails after startup, fall back to keyword-only and reflect it in `degraded` and `ava status` without restarting in `Sources/AvaCore/Embed/CapabilityLadder.swift` (FR-51)
- [ ] T128 [US7] Verify `ava uninstall` leaves the fixture vault byte-identical, extending `Tests/IntegrationTests/VaultImmutabilityTests.swift`

**Checkpoint**: All seven stories independently functional.

---

## Phase 10: Polish & Cross-Cutting Concerns

- [ ] T129 [P] Write `docs/runbook.md` — install, first run, and recovery from each FR-48/FR-49 condition, mapped to `ava doctor` exit codes 10–13 (SC-019, NFR-11; PRD §10 deliverable)
- [ ] T130 [P] Write `docs/README-template.md` giving the navigation layer consistent input (FR-37, FR-41; PRD §10 deliverable)
- [ ] T131 [P] Write `docs/vault-instructions-template.md` for the user to copy into their vault root — `ava setup` prints the destination but **must not** write it, since Principle I forbids writing to the vault (PRD §10 deliverable)
- [ ] T132 Write `Tests/IntegrationTests/OfflineTests.swift` running a full rebuild and search with networking disabled, with assets already provisioned (**SC-011**, NFR-6, Principle III)
- [ ] T133 Measure and record cold-start time — loading the float16 vector matrix at daemon start — and set a documented budget in `research.md` as RES-014, closing analyze finding **U2**
- [ ] T134 [P] Run `ava bench --latency --iterations 200` and assert p95 < 500 ms at fixture scale in `benchmarks/latency-baseline.json` (SC-015, NFR-1)
- [ ] T135 [P] Measure sustained CPU with the vault unchanged over 10 minutes and assert **< 5%** in `docs/runbook.md` (SC-017, NFR-5)
- [ ] T136 [P] Measure resident memory and assert it matches the `chunks × 1KB + 16MB` model against the 8GB floor in `docs/runbook.md` (SC-017, Δ1)
- [ ] T137 Time a full rebuild at fixture scale and record it against the 10-minute target, noting the expected breach above ~85k chunks is by design in `docs/runbook.md` (SC-016, Δ2, RES-012)
- [ ] T138 [P] Resolve analyze finding **T1** — unify "Passage" (spec) and `chunk` (schema) terminology, or document the mapping explicitly in `data-model.md`
- [ ] T139 Run the full [quickstart.md](./quickstart.md) validation end to end and record results in `docs/runbook.md`
- [ ] T140 🚫 **Blocked on user**: author `benchmarks/queries.jsonl` — 30+ real query/note pairs against the real vault — then run `ava bench --pairs benchmarks/queries.jsonl` and assert ≥80% top-5 recall (**SC-002**). Until this passes, RES-002's model choice and RES-007's fusion parameters remain defaults rather than validated decisions

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies
- **Foundational (Phase 2)**: depends on Setup — **blocks all user stories**. T007–T010 are constitutional and must land first
- **US1 (Phase 3)**: depends on Foundational
- **US2 (Phase 4)**: depends on Foundational; slots into US1's indexer via the `ExclusionPolicy` hook created in T020, so it needs no US1 rework
- **US3–US7 (Phases 5–9)**: depend on Foundational; each can proceed in parallel once US1's indexer and search exist
- **Polish (Phase 10)**: depends on the desired stories being complete

### User Story Dependencies

- **US1 (P1)** — no story dependencies. The MVP.
- **US2 (P1)** — independent of US1's *search* work, but shares its indexer. Ship with US1.
- **US3 (P2)** — needs US1's indexer to have something to keep current.
- **US4 (P2)** — needs US1's search for the FR-41 ranking clauses; folder tools are otherwise standalone.
- **US5 (P2)** — fully independent given the indexer; different parsers, different fixtures.
- **US6 (P3)** — needs US1's `RankFusion` for the tag ranked list (T113). Everything else is standalone.
- **US7 (P3)** — reads state the other stories produce; no story depends on it.

### Within Each Story

Tests → parsers/models → services → tool registration → verification run.

### Parallel Opportunities

- Phase 1: T003, T004, T005 together
- Phase 2: T015, T016, T017, T023, T024 together after T011–T014
- Every story's test tasks are `[P]` and can be written together
- US5 and US6 touch disjoint files and can proceed fully in parallel
- Phase 10: T129, T130, T131 together; T134, T135, T136, T138 together

---

## Parallel Example: User Story 1

```bash
# All US1 tests together (write first, confirm they fail):
Task: "Contract test for ava_search in Tests/ContractTests/SearchToolContractTests.swift"
Task: "Chunker 256-token invariant in Tests/AvaCoreTests/ChunkerTests.swift"
Task: "Semantic recall regression in Tests/IntegrationTests/SemanticRecallTests.swift"
Task: "Exact-term SC-003 in Tests/IntegrationTests/ExactTermTests.swift"
Task: "float16 ranking parity in Tests/AvaCoreTests/VectorStoreTests.swift"

# Then the independent implementation units:
Task: "MarkdownParser in Sources/AvaCore/Parse/MarkdownParser.swift"
Task: "MetadataInference in Sources/AvaCore/Parse/MetadataInference.swift"
Task: "ContextualEmbedder in Sources/AvaCore/Embed/ContextualEmbedder.swift"
Task: "SentenceEmbedder in Sources/AvaCore/Embed/SentenceEmbedder.swift"
Task: "KeywordSearch in Sources/AvaCore/Search/KeywordSearch.swift"
```

---

## Implementation Strategy

### MVP: US1 + US2 together

The spec places both at P1, and the pairing is deliberate rather than incidental — US1 alone is a
demo, because a retrieval tool that cannot be trusted with a private journal will not be pointed at
a real vault. US2 slots into the `ExclusionPolicy` hook created in T020, so shipping them together
costs no rework.

1. Phase 1 → Phase 2 (constitutional guarantees first: T007–T010)
2. Phase 3 (US1) → **stop and validate** against `benchmarks/dev-queries.jsonl`
3. Phase 4 (US2) → **stop and validate** — all four negatives return empty
4. Point it at the real vault

### Incremental delivery after MVP

US3 (freshness) is the highest-value next increment: it converts a tool you remember to refresh into
infrastructure you forget about. Then US5 (PDFs) or US4 (navigation) depending on whether reference
material or orientation matters more day to day. US6 and US7 sharpen and harden.

### Model routing

Per project guidance: **Sonnet 5** for the bulk of implementation once a task is well-specified here.
**Opus 4.8** for T033 (chunking), T037 (vector store), T039 (fusion), T069 (event replay), T073
(hash diffing) — the places where a wrong call is expensive to unwind. **Fable 5** for T129–T131,
the prose deliverables, subject to confirming it appears in the model picker.

Run `/speckit-implement` **per phase**, not against the whole file — a single mega-run is where
context and cost blow up and where quality quietly degrades.

### Notes

- `[P]` = different files, no dependency on incomplete work
- Verify tests fail before implementing
- Commit after each task or logical group
- T140 is the only task blocked on something outside the codebase
