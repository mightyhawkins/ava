# Implementation Plan: Vault Retrieval

**Branch**: `001-vault-retrieval` | **Date**: 2026-07-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-vault-retrieval/spec.md`

**Phase 0**: [research.md](./research.md) · **Phase 1**: [data-model.md](./data-model.md),
[contracts/](./contracts/), [quickstart.md](./quickstart.md)

---

## Summary

A Swift 6.2 background service and MCP server that indexes an Obsidian vault into a disposable
SQLite cache and exposes ten read-only retrieval tools to Claude Code.

Retrieval fuses two arms with Reciprocal Rank Fusion: dense vectors from Apple's
`NLContextualEmbedding` (512-dim, mean-pooled) and BM25 from SQLite FTS5. The keyword arm is not a
nicety — it is what delivers SC-003, since dense vectors are systematically blind to rare tokens
like proprietary acronyms. Vector search is exact brute-force via Accelerate BLAS, measured at
2.8 ms over 30k chunks and 28.2 ms over 300k, so no approximate index is warranted at any scale in
scope. Freshness comes from FSEvents with a persisted event cursor, which is what lets a git pull
made while the daemon was stopped be reconciled without the user running anything.

Four design questions the spec deferred are now closed on measured evidence: chunking is bounded at
**256 tokens** because that is `maximumSequenceLength` and text beyond it is silently dropped; the
model is `NLContextualEmbedding` with a declared fallback ladder; fusion is weight-free RRF because
the constitution forbids tuning weights before the SC-002 benchmark exists; and reranking is
deferred because `SystemLanguageModel` reports `.unavailable(.appleIntelligenceNotEnabled)` on this
machine.

---

## Technical Context

**Language/Version**: Swift 6.2 (Command Line Tools sufficient — full Xcode not required)

**Primary Dependencies**: OS frameworks only — NaturalLanguage, Vision, PDFKit, Accelerate,
CoreServices (FSEvents), SQLite3, Foundation. Exactly one **runtime** external package:
[`modelcontextprotocol/swift-sdk`](https://github.com/modelcontextprotocol/swift-sdk) ≥ 0.11.0,
source-built via SPM, linked to `ava` alone. Plus one **test-only** package,
[`swiftlang/swift-testing`](https://github.com/swiftlang/swift-testing) ≥ 6.1.0 — required because
CLT ships no usable test framework, and verified absent from both shipped binaries (RES-009
amendment).

**Storage**: SQLite 3.51.0 (system, FTS5 verified) at
`~/Library/Application Support/ava/index.sqlite`. Vectors as **float16** BLOBs, loaded into one flat
contiguous array at startup and scanned in 8,192-vector tiles. **Nothing derived is ever written
inside the vault.**

**Testing**: `swift test` (swift-testing / XCTest), plus contract tests per
[contracts/](./contracts/) and a source-guard test that fails if any filesystem write API appears in
code that touches vault paths.

**Target Platform**: macOS 26.1, Apple Silicon. Single user, single machine.

**Project Type**: Background daemon + CLI (which hosts the MCP stdio server as `ava serve`) — two
executables over a shared core library

**Performance Goals**: p95 search < 500 ms (NFR-1) — vector scan consumes 4.3 ms of that today,
47.8 ms at 10× scale. Saved file searchable within 5 s (NFR-2). Full rebuild < 10 min (NFR-3) —
measured 3.6 min at current scale with 8 workers.

**Constraints**: Zero runtime network (C8). Vault strictly read-only (C4). No third-party binaries
(C5). OS-supplied models only (C6). Index fully reconstructable (C7). **8 GB RAM is a hard floor**
(user decision — see below).

**Scale/Scope**: ~3,000 notes + ~300 PDFs ≈ 30,000 chunks today; NFR-4 design target 10× that.
Vector storage at float16: **29 MB today, 293 MB at 10× scale**, plus a fixed 16 MB scan tile.

> ✅ **Input conflict resolved (2026-07-21).** The PRD specifies a 16 GB machine; this one measures
> **8 GB**. The user's decision is that **8 GB is a hard floor regardless of the target machine**, so
> float16 vector storage ships from day one rather than as a later switch — retrofitting a storage
> precision change after the schema is in use is exactly the migration Principle II exists to avoid.
> NFR-5's "appropriate to a 16GB machine" wording should be amended in a future PRD revision.

---

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design.*

| # | Principle | Verdict | How this design satisfies it |
|---|---|---|---|
| I | Vault Is Read-Only ⛔ | ✅ PASS | Single `VaultReader` choke point, all handles `O_RDONLY`; derived state at `~/Library/Application Support/ava/`; source-guard test forbids write APIs outside that type; SC-010 asserts clean `git status` after a full lifecycle |
| II | Index Is a Disposable Cache ⛔ | ✅ PASS | Every table reconstructable; `ava reindex --full` is always the remedy (exit code 21 says so); per-document transactions give SC-012; no migration path is ever needed because rebuilding is free |
| III | Zero Network at Runtime ⛔ | ✅ PASS | `requestEmbeddingAssets` confined to `ava setup` (install-time, not runtime) and asserted by test to appear in exactly one file; runtime only *reads* `hasAvailableAssets`; SC-011 runs the system with Wi-Fi off |
| IV | On-Device, OS-Supplied Models ⛔ | ✅ PASS | `NLContextualEmbedding` + `NLEmbedding` (NaturalLanguage), Vision OCR — all OS-supplied. No hub, no vendored weights. FoundationModels eliminated as an embedding source by inspection, not assumption |
| V | One Runtime, No Third-Party Binaries | ✅ PASS | Swift only; one source-built runtime SPM package (official MCP SDK) plus one test-only package (swift-testing), neither a binary. `nm` confirms **0** Testing symbols in `ava` and `ava-indexd`, so the shipped artefact carries one dependency exactly. GRDB deliberately rejected to hold the runtime count there |
| VI | Structure Discovered, Not Assumed | ✅ PASS | Ranking uses content, frontmatter, tags, links, and folder READMEs only. `path_prefix` exists solely as a *caller-supplied filter*, never as a system inference. Ambiguous wiki links are reported rather than resolved by path convention |
| VII | Privacy and Exclusion Absolute | ✅ PASS | INV-1 — exclusion applied before insert, so nothing excluded ever reaches storage; no excluded-path table; `quality_issue.detail` forbidden from quoting content; SC-009 inspects the database directly, not just responses |
| VIII | Degrade, Never Fail | ✅ PASS | Three-rung capability ladder (contextual → sentence → keyword-only); RRF over one list is that list, so FR-51 needs no special case; empty results are valid envelopes; unreadable PDFs become quality issues, not run failures |

**Post-Phase-1 re-check**: unchanged — all eight still PASS. No Phase 1 decision weakened a
principle. The one accepted shortfall (below) is a conflict between two PRD *targets*, not a
principle violation, and is therefore eligible for Complexity Tracking.

---

## Project Structure

### Documentation (this feature)

```text
specs/001-vault-retrieval/
├── plan.md              # This file
├── research.md          # Phase 0 — measured decisions RES-000…RES-013
├── data-model.md        # Phase 1 — schema, invariants, lifecycle
├── quickstart.md        # Phase 1 — reproducible validation per SC
├── contracts/
│   ├── mcp-tools.md     # Ten MCP tools
│   └── cli.md           # ava CLI surface
├── checklists/
│   └── requirements.md  # Spec quality checklist (complete)
└── tasks.md             # Phase 2 — NOT created by /speckit-plan
```

### Source Code (repository root)

```text
Package.swift

Sources/
├── AvaCore/                     # the shared library — everything testable lives here
│   ├── Vault/
│   │   ├── VaultReader.swift        # ONLY type permitted to open vault paths (Principle I)
│   │   ├── ExclusionRules.swift     # ignore-file + frontmatter privacy (FR-6…FR-9)
│   │   └── PathSafety.swift         # spaces, apostrophes, symlink escape (SC-014, INV-5)
│   ├── Parse/
│   │   ├── MarkdownParser.swift     # frontmatter, headings, body
│   │   ├── TagExtractor.swift       # code-span masking (FR-16), hierarchy (FR-17)
│   │   ├── LinkExtractor.swift      # wiki + md links, resolution states (FR-18)
│   │   └── PDFExtractor.swift       # PDFKit text, Vision OCR fallback (FR-19, FR-20)
│   ├── Chunk/
│   │   └── Chunker.swift            # heading-aware, ≤256 tokens, content-hashed (RES-004)
│   ├── Embed/
│   │   ├── EmbeddingProvider.swift  # protocol + three-rung ladder (RES-002)
│   │   ├── ContextualEmbedder.swift # NLContextualEmbedding, mean-pooled
│   │   ├── SentenceEmbedder.swift   # NLEmbedding fallback
│   │   └── EmbedderPool.swift       # one model instance per worker (RES-012)
│   ├── Index/
│   │   ├── Database.swift           # thin SQLite3 wrapper, statement cache
│   │   ├── Schema.swift             # DDL + schema_version
│   │   ├── Indexer.swift            # lifecycle state machine (data-model.md)
│   │   └── Reconciler.swift         # FSEvents replay + periodic scan (RES-011)
│   ├── Search/
│   │   ├── VectorStore.swift        # float16 matrix, tiled convert + cblas_sgemv (RES-005)
│   │   ├── KeywordSearch.swift      # FTS5 + bm25 (RES-006)
│   │   ├── RankFusion.swift         # RRF k=60 (RES-007)
│   │   ├── Reranker.swift           # protocol + no-op; FoundationModels deferred (RES-008)
│   │   └── ResponseBudget.swift     # truncation + honest reporting (FR-35)
│   ├── Navigate/
│   │   └── FolderIndex.swift        # README-backed, degrades to derived (FR-38…FR-41)
│   └── Health/
│       ├── HealthReporter.swift     # FR-48
│       └── QualityReporter.swift    # FR-49, content-free details (NFR-10)
├── ava/                         # CLI executable — contracts/cli.md
│   └── Commands/
│       └── ServeCommand.swift       # `ava serve` — MCP stdio server, contracts/mcp-tools.md
└── ava-indexd/                  # launchd daemon — FSEvents owner (FR-43)

Tests/
├── AvaCoreTests/                # unit
├── ContractTests/               # one per MCP tool + CLI command
├── IntegrationTests/            # SC-001…SC-014 against a fixture vault
└── Fixtures/
    └── Andrew's Test Vault (v2)/   # name is deliberate — SC-014 runs everywhere by default

docs/                            # PRD §10 prose deliverables — see below
├── runbook.md                       # operations runbook: install, first run, recovery (SC-019)
├── README-template.md               # template for folder READMEs (FR-37, FR-41)
└── vault-instructions-template.md   # for the user to copy into their vault root

tools/
├── probes/                      # the Phase 0 measurement scripts, kept runnable
└── fixtures/
    └── make_scanned_pdf.swift   # generates the image-only PDF (SC-008 fixture)

benchmarks/
├── README.md                    # why the two files below are NOT interchangeable
├── dev-queries.jsonl            # 32 synthetic queries — regression only, NOT SC-002
└── queries.jsonl                # real user-authored pairs — ABSENT, gates ranking work
```

**Structure Decision**: Single Swift package, one core library plus **two** thin executables. The
split is forced by the requirements rather than by taste: FR-43 demands indexing continue when
Claude Code is absent (a daemon), and FR-50 demands diagnosis independent of Claude Code (a CLI).

The MCP server is `ava serve`, a subcommand rather than a third binary. It is still a separate
short-lived process — Claude Code spawns it — but shipping one installed executable rather than two
keeps install and removal a single step, which is what NFR-11 is asking for. `contracts/cli.md` and
`quickstart.md` were already written against `ava serve`.

All logic lives in `AvaCore` so both executables stay thin and the tests target one place. INV-6
follows the same seam: `ava-indexd` is the only writer; the CLI, including `ava serve`, opens the
database read-only.

### PRD §10 deliverables beyond the running system

Four artifacts the PRD requires that are not code. They were absent from this plan's first draft and
are recorded here so `/speckit-tasks` cannot silently omit them.

| Deliverable | Home | Covers | Notes |
|---|---|---|---|
| Retrieval quality benchmark | `benchmarks/queries.jsonl` | SC-002 | **User-authored, absent.** The one blocking dependency — see below. A synthetic stand-in (`dev-queries.jsonl`, 32 queries over a fixture vault) exists for regression detection only and explicitly does **not** satisfy SC-002 |
| Operations runbook | `docs/runbook.md` | SC-019, NFR-11 | Must cover install, first run, and recovery from each FR-48/FR-49 failure condition, mapped to `ava doctor` exit codes 10–13 |
| README template | `docs/README-template.md` | FR-37, FR-41 | Gives the navigation layer consistent input; ships as a template, never written into the vault |
| Vault-root instruction file | `docs/vault-instructions-template.md` | FR-34, FR-38 | Tells Claude Code when to use navigation vs. search vs. the Writing Style document |

**The instruction file has a constitutional wrinkle worth stating explicitly**: it belongs at the
*vault root*, but Principle I forbids ava from writing anything into the vault. So it ships as a
template that **the user copies in themselves**, and `ava setup` prints the suggested destination
rather than creating the file. Its content is duplicated as MCP tool descriptions
([contracts/mcp-tools.md](./contracts/mcp-tools.md#tool-selection-guidance-ships-as-mcp-tool-descriptions)),
so tool selection still works correctly for a user who never copies it in.

These are prose, not code. Per the project's model-routing guidance they are candidates for Fable 5
— **conditional on confirming it appears in the model picker**, which has not been checked.

---

## Complexity Tracking

> One accepted shortfall. It is a conflict between two PRD targets, not a constitutional violation —
> Principles I–IV all pass.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| **NFR-3 (< 10 min full rebuild) is not met at the NFR-4 10× design target** — measured 35.5 min for 300k chunks at 140.7 chunks/sec with 8 workers | Embedding throughput is bounded by the Neural Engine, a shared serial resource: 8 workers yield 2.6×, not 8×. The only OS-supplied alternative (`NLEmbedding`) is not faster and scored *worse* on the paraphrase probe (2/3 vs 3/3). C6 forbids the obvious fix — a faster third-party embedding model | **Approximate/quantised embedding**: no OS-supplied option exists; a hub model violates Principle IV. **Larger chunks**: already at the 256-token ceiling; exceeding it silently truncates. **Drop the dense arm**: abandons SC-002 entirely. **Accept it**: chosen — full rebuild is the rare path (FR-45 incremental is proportional to what changed), rebuilds are resumable (SC-012) and retrieval stays live throughout (NFR-8), so a long rebuild is degraded service rather than an outage. At *today's* scale NFR-3 passes comfortably at 3.6 min |

**✅ Accepted by the user (2026-07-21).** NFR-3 remains binding at current scale and is understood
not to hold at the NFR-4 design target; a future PRD revision should scope its wording accordingly.

---

## What gates implementation

| # | Item | Status |
|---|---|---|
| Q1 | Target machine memory | ✅ resolved — 8 GB hard floor, float16 from day one |
| Q2 | RES-012 rebuild shortfall at 10× scale | ✅ resolved — accepted as degraded behaviour |
| Q3 | Enable Apple Intelligence to make reranking evaluable | ⚪ optional, deferred by design |
| Q4 | **SC-002 benchmark — 30+ real query/note pairs** | 🚫 **blocking** ranking validation |

Q4 is the only remaining blocker. Per the constitution's Quality Gates, RES-007's fusion parameters
and RES-002's model choice remain *defaults* rather than validated *decisions* until it exists.
Everything else — parsing, indexing, freshness, navigation, health, the read-only guarantees — can
proceed immediately and is unaffected by it.

This is not a formality. RES-002 measured only a ~0.03 discrimination margin between correct and
distractor documents; the benchmark is what would reveal whether `NLContextualEmbedding` clears
SC-002's 80% bar at all. **That is the largest single product risk in this plan**, and it is
answerable in an afternoon of writing down real queries.

Suggested sequencing: build the benchmark harness (`ava bench`) alongside User Story 1 rather than
after it, so the first real ranking measurement arrives with the first working search.
