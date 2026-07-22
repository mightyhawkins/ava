# Phase 0 — Research: Vault Retrieval

**Feature**: `specs/001-vault-retrieval` | **Date**: 2026-07-21
**Spec**: [spec.md](./spec.md) | **Constitution**: [v1.0.0](../../.specify/memory/constitution.md)

Every decision below was verified by executing code on the target machine rather than recalled
from documentation. Measurement commands are reproducible from
`specs/001-vault-retrieval/quickstart.md`.

---

## 0. Measured environment

| Property | Measured value | PRD said |
|---|---|---|
| macOS | 26.1 (build 25B78), SDK 26.0 | "current macOS" ✅ |
| Chip | Apple M1, 8 active cores | "Apple Silicon" ✅ |
| **RAM** | **8 GB** | **16 GB** ⚠️ **conflict** |
| Swift | 6.2 (Command Line Tools only — no full Xcode) | not specified |
| Python | 3.14.4 | not specified |
| SQLite | 3.51.0 system build, **FTS5 confirmed working** | not specified |
| Frameworks present in SDK | FoundationModels, NaturalLanguage, Vision, PDFKit, CoreML, Accelerate, CoreSpotlight | — |

> ✅ **RES-000 — Environmental conflict, RESOLVED by user decision (2026-07-21).** The PRD (§5) and
> NFR-5 specify a 16 GB machine; this machine reports 8 GB. **Decision: 8 GB is a hard floor
> regardless of what the target machine has.** The system must run comfortably in 8 GB, so float16
> vector storage ships from day one rather than as a later switch (RES-005). This supersedes NFR-5's
> "appropriate to a 16GB machine" wording, which should be amended in a future PRD revision.

Only Command Line Tools are installed. This is sufficient: Swift Package Manager, `swift build`,
and `swift test` all work without full Xcode, which is good for NFR-11 (operability) — the user
never needs a 15 GB IDE install to build or repair the system.

---

## RES-001 — Runtime and language

**Decision**: **Swift 6.2**, built with Swift Package Manager, targeting macOS 26.

**Rationale**: C6 requires semantic capability from OS-supplied models. Every such model is behind
an Apple framework (NaturalLanguage, Vision, PDFKit). Swift binds to these natively with no bridge.
The embedding hot path enumerates per-token vectors hundreds of thousands of times during a
rebuild; crossing a Python↔ObjC bridge on that path would dominate the cost. Swift is a mainstream
runtime (C5 ✓), is already present via Command Line Tools, and produces a single self-contained
binary with no interpreter to install (NFR-11 ✓).

**Alternatives considered**:
- *Python 3.14 + PyObjC*: viable and satisfies C5 in the letter. Rejected because the per-token
  enumeration bridge cost is on the critical path of NFR-3, and because shipping a Python
  environment complicates install/remove (NFR-11).
- *Rust / Go*: no first-class binding to NaturalLanguage. Would require a Swift or ObjC shim
  anyway, adding a language rather than removing one.

---

## RES-002 — Semantic capability (closes spec §Deferred item 4)

**Decision**: **`NLContextualEmbedding`** (NaturalLanguage) as primary, mean-pooled over token
vectors, with a declared three-step degradation ladder.

Measured on this machine:

| | `NLContextualEmbedding` | `NLEmbedding.sentenceEmbedding` |
|---|---|---|
| Dimension | 512 | 512 |
| **Max sequence length** | **256 tokens** | unbounded (accepted 1,880 chars) |
| Output | per-token vectors (needs pooling) | single vector |
| Requires downloadable assets | **yes** — `hasAvailableAssets` = `true` here | no, ships with OS |
| Top-1 correct on paraphrase probe | **3 / 3** | 2 / 3 |
| Avg margin over best distractor | **+0.0355** | +0.0315 |

The paraphrase probe used queries sharing almost no vocabulary with their target, against four
plausible distractors each — a miniature of the SC-002 test. `NLContextualEmbedding` won, but
**both margins are thin (~0.03 on a scale of 2)**. This is the single most important caveat in this
document: neither model is strongly discriminative, and the choice between them cannot be
considered settled until the real SC-002 benchmark exists.

**Degradation ladder** (implements FR-51, NFR-8):

1. `NLContextualEmbedding` — primary. Assets confirmed present on this machine.
2. `NLEmbedding.sentenceEmbedding(for: .english)` — always available, no assets, weaker. Used when
   contextual assets are absent.
3. **FTS5 keyword-only** — used when no embedding model loads. Retrieval still answers, and says so.

**Rationale**: `NLContextualEmbedding` is a genuine contextual transformer; `NLEmbedding` is closer
to pooled static word vectors, which is consistent with its weaker measured margin. Both are
OS-supplied, satisfying C6 with no public model hub involved.

**Alternatives considered**:
- *`FoundationModels` for embeddings*: **eliminated by inspection.** The framework's 1,492-line
  Swift interface contains zero occurrences of `embed`, `vector`, or `similarit`. It exposes
  `SystemLanguageModel`, `LanguageModelSession`, `Generable`, `Tool` — generation only. It is a
  reranking candidate (RES-008), never an embedding source.
- *Any Hugging Face / sentence-transformers model*: prohibited by Constitution Principle IV. This
  is the constraint that motivated the project; vendoring such a model into the repo would satisfy
  the letter of "no network" while defeating the purpose.

---

## RES-003 — Contextual embedding assets vs. C8 (no runtime network)

**Decision**: Asset provisioning happens **only** during an explicit `ava setup` install step.
The runtime never calls `requestEmbeddingAssets`.

`NLContextualEmbedding` exposes `hasAvailableAssets` and
`requestEmbeddingAssetsWithCompletionHandler:`. The latter is a network operation. Constitution
Principle III forbids network calls **at runtime**; installation is not runtime.

**Contract**:
- `ava setup` may call `requestEmbeddingAssets` once, with the user informed that this step
  requires network. It is the only place in the codebase permitted to reference that selector.
- The daemon and MCP server check `hasAvailableAssets` at startup. If `false`, they descend the
  RES-002 ladder and report the degradation (FR-48, FR-51). They **never** request assets.
- A unit test asserts `requestEmbeddingAssets` appears in exactly one file, mirroring the
  vault-write guard in RES-010.

This makes NFR-6 ("zero network calls at runtime, demonstrable with networking disabled")
literally true and testable: with assets already provisioned, the whole system runs with Wi-Fi off.

---

## RES-004 — Chunking (closes spec §Deferred item 3)

**Decision**: Structure-aware chunks bounded at **≤256 tokens**, targeting 180–220 tokens, with
~15% overlap, never crossing a Markdown heading boundary.

**Rationale**: The 256-token ceiling is not a tuning choice — it is
`NLContextualEmbedding.maximumSequenceLength`, measured on this machine. Text beyond it is silently
ignored by the model, so any chunk larger than 256 tokens would be **partially unindexed**, an
invisible correctness bug. Targeting 180–220 leaves headroom for the tokenizer disagreeing with our
estimate.

Heading-aligned boundaries serve FR-25 (a returned passage should be a coherent unit a reader can
judge) and C3 (structure from content, not paths). Overlap prevents a concept straddling a boundary
from being retrievable by neither chunk.

**Chunk identity is a content hash**, which is what makes FR-45 work: editing one paragraph of a
5,000-word note changes the hash of one or two chunks; the rest are matched by hash and never
re-embedded. This also gives FR-4 (rename preserves content) for free — chunk hashes are
path-independent, so a moved file re-associates its existing chunks instead of re-embedding them.

**Alternatives considered**:
- *Fixed-size character windows*: simpler, but cuts mid-sentence and produces passages that read as
  fragments, weakening FR-25.
- *Whole-note embedding*: fails FR-25 (no passage identification) and FR-45 (any edit re-embeds
  everything), and would truncate every note over 256 tokens.

---

## RES-005 — Vector storage and search

**Decision**: Brute-force exact cosine over a flat in-memory matrix held as **float16**, scanned in
tiles via **Accelerate** (`vImageConvert_Planar16FtoPlanarF` → `cblas_sgemv`). Vectors persist as
float16 BLOBs in SQLite. **No ANN index, no vector database.**

Measured (512-dim, L2-normalised so cosine reduces to a dot product, so the scan is one
matrix-vector multiply):

| Corpus | scalar loop | fp32 BLAS | **fp16 tiled BLAS** | fp32 resident | **fp16 resident** |
|---|---|---|---|---|---|
| 30,000 chunks (~current vault) | 12.4 ms | 2.5 ms | **4.3 ms** | 58.6 MB | **29.3 MB** |
| 300,000 chunks (10× — NFR-4 target) | 135.4 ms | 26.7 ms | **47.8 ms** | 585.9 MB | **293.0 MB** |

Top-score delta between fp32 and fp16 paths: **0.000010** — far below any margin that could reorder
results (compare RES-002's ~0.03 inter-document margins).

**Rationale**: Exact search is simultaneously the fastest thing to build, the easiest to reason
about, and fast enough. An approximate index would buy nothing at these latencies and would cost a
third-party dependency (C5 pressure), an approximation that complicates SC-007 ("rebuild produces
functionally identical results"), and a second structure to keep consistent (C7 pressure).

**Memory is the real constraint, not latency**, and per RES-000 the system must fit 8 GB as a hard
floor. float16 halves resident memory for a 1.8× latency cost that is irrelevant against the budget:
47.8 ms at ten times the target scale is 9.6% of NFR-1's 500 ms. **float16 therefore ships from day
one**, not as a deferred optimisation — retrofitting a storage precision change after the schema is
in use is exactly the kind of avoidable migration Principle II exists to prevent.

Tiling keeps scratch memory constant (8,192 vectors × 512 × 4 B = 16 MB) regardless of corpus size,
so resident memory is `chunks × 1 KB` plus a fixed 16 MB.

int8 quantisation (147 MB at 10× scale) remains available if the corpus ever exceeds the NFR-4
target, but is not needed and is not built.

---

## RES-006 — Keyword retrieval

**Decision**: **SQLite FTS5** with BM25 ranking, using the system SQLite (3.51.0), accessed through
`import SQLite3`.

Verified working on this machine: `CREATE VIRTUAL TABLE … USING fts5(…)` plus a `MATCH` query
returned the expected row. FTS5 is compiled into Apple's system SQLite, so this adds **zero**
dependencies and no binary (C5 ✓).

FTS5 is what delivers SC-003 (a proprietary acronym must find its defining note). Dense embeddings
are systematically bad at rare tokens — an acronym the model never saw in training has no
meaningful vector — so the keyword arm is not a nicety, it is the acceptance criterion.

**Alternatives considered**:
- *GRDB.swift*: reputable, battle-tested, permitted by C5. Rejected to hold the external dependency
  count at one (RES-009): the schema is small, and hand-rolling a thin statement wrapper is
  well-specified work that keeps install/remove trivial (NFR-11). Revisit if the wrapper exceeds
  ~400 lines.
- *CoreSpotlight*: OS-supplied and tempting, but it indexes into a system store outside our
  control, which conflicts with C7 (fully reconstructable, disposable) and FR-8 (excluded content
  must not persist anywhere).

---

## RES-007 — Hybrid fusion (closes spec §Deferred item 2)

**Decision**: **Reciprocal Rank Fusion (RRF)**, `score = Σ 1/(k + rank_i)` with `k = 60`, over the
dense ranking and the FTS5/BM25 ranking. Tag matches (FR-28) enter as a third ranked list rather
than as a multiplier.

**Rationale**: This is deliberately the *weight-free* choice. The constitution's Quality Gates
forbid finalising ranking weights without the SC-002 benchmark, and that benchmark does not exist
yet. RRF needs no tuned weights and no score normalisation between two scales that are not
comparable (cosine similarity vs. BM25), so it is a principled default rather than a guess that
would need unpicking later. When the benchmark exists, weighted fusion can be evaluated *against*
RRF as the baseline.

RRF also degrades correctly: if the dense arm is unavailable (RES-002 rung 3), fusion over a single
list is just that list, so FR-51 needs no special case. And because tags are a *list* rather than a
filter, an imperfect tag guess reorders results instead of emptying them — exactly FR-28.

**Alternatives considered**:
- *Weighted sum of normalised scores*: probably better once tuned, but tuning without the benchmark
  is unfalsifiable, and normalising BM25 against cosine requires assumptions that change with
  corpus size.

---

## RES-008 — Reranking (closes spec §Deferred item 1)

**Decision**: **Not implemented in this feature.** Define the interface, ship it disabled, gate on
runtime availability.

**Measured**: `SystemLanguageModel.default.availability` returns
`.unavailable(.appleIntelligenceNotEnabled)` on this machine. The on-device LLM is **not usable
today** — the hardware is eligible but Apple Intelligence is switched off.

**Rationale**: The PRD already requires that reranking be opt-in because it cannot meet NFR-1. It is
therefore not on any critical path. Building it now would mean building against a capability that
cannot currently be executed or benchmarked. The plan defines a `Reranker` protocol and a
no-op implementation so the seam exists, and defers the FoundationModels implementation until
(a) Apple Intelligence is enabled and (b) the SC-002 benchmark can prove it earns its latency.

**User action if reranking is wanted later**: enable Apple Intelligence in System Settings. No code
change is required to detect it — availability is checked at runtime.

---

## RES-009 — Dependencies

**Decision**: exactly **one runtime** external package, plus **one test-only** package.

| Dependency | Scope | Purpose | Why permitted under C5 |
|---|---|---|---|
| [`modelcontextprotocol/swift-sdk`](https://github.com/modelcontextprotocol/swift-sdk) (≥0.11.0) | **runtime** | MCP server + `StdioTransport` | Official SDK, open source, built from source by SPM, no binary, no runtime network |
| [`swiftlang/swift-testing`](https://github.com/swiftlang/swift-testing) (≥6.1.0) | **test only** | Test framework | Apple's own, source-built, and **never linked into a shipped binary** |

Everything else is an OS framework: NaturalLanguage, Vision, PDFKit, Accelerate, CoreServices
(FSEvents), SQLite3, Foundation.

### Amendment (2026-07-22, during T006) — why a second package

The original decision was "exactly one external package". Building Phase 1 disproved the assumption
underneath it: **with Command Line Tools only, there is no usable test framework at all.**

Measured on this machine:

- `XCTest` is **absent** from the CLT toolchain entirely — no `XCTest.swiftmodule` anywhere.
- The bundled swift-testing is **broken**: `Testing.framework` has a complete `.swiftmodule`, but
  its companion `_Testing_Foundation.framework` ships a binary whose `Modules` symlink
  (`→ Versions/Current/Modules`) is **dangling**. `import Testing` therefore fails with
  `no such module '_Testing_Foundation'` even with an explicit `-F` search path.
- No swift.org toolchain is installed.

So the options were: require full Xcode (~15 GB, and it would not help CI or a second machine), or
take swift-testing as an SPM package. The package route was verified working in a scratch project
before being adopted — testing library 6.3.2, tests pass.

**Why this is not a dilution of C5 / Principle V.** The constraint's purpose is to keep the
*shipped* artefact free of third-party binaries and the *install* footprint to one runtime. A
test-only, source-built dependency touches neither. Verified rather than asserted:

```
nm -a .build/debug/ava        | grep -c '7Testing'   ->  0
nm -a .build/debug/ava-indexd | grep -c '7Testing'   ->  0
```

The dependency budget is therefore restated as **one runtime dependency** — still MCP, still linked
to `ava` alone — and test-only dependencies held to the same "reputable, open source, source-built"
bar. Any future addition to the *runtime* column still needs an explicit amendment here.

Hand-rolling MCP was considered. Rejected: the protocol has a versioned handshake and evolving
capability negotiation, so tracking it by hand is ongoing work with no upside, and the official SDK
is a source dependency rather than a binary.

---

## RES-010 — Vault read-only enforcement (Principle I)

**Decision**: Defence in depth — the constitution demands that write capability *not exist*, not
merely go unused.

1. **Single choke point**: one `VaultReader` type is the only code permitted to open vault paths.
   All handles opened `O_RDONLY`.
2. **Source guard test**: a test scans the source tree for write APIs (`FileManager.create*`,
   `removeItem`, `moveItem`, `write(to:`, `FileHandle(forWriting`, `O_WRONLY`, `O_RDWR`) and fails
   if any appears in a file that touches vault paths outside `VaultReader`.
3. **Behavioural test**: SC-010 — run a full create/edit/rename/delete cycle against a fixture
   vault under git, then assert `git status --porcelain` is empty.
4. **Derived state lives outside the vault**, at `~/Library/Application Support/ava/`.

Note that reading the ignore file and folder READMEs *from* the vault is fine — C4 constrains
writes, not reads.

---

## RES-011 — Freshness architecture

**Decision**: FSEvents (CoreServices) + debounce + periodic reconciliation.

- **FSEvents stream** on the vault root, which satisfies FR-42/FR-43 and, critically, FR-46: the
  stream carries a persistent `FSEventStreamEventId`. Persisting the last-processed ID lets the
  daemon **replay everything that changed while it was stopped** — a git pull, a checkout, a bulk
  move — without the user running anything.
- **Debounce ~2 s** of quiet before processing (FR-44). This fits inside NFR-2's 5 s budget while
  collapsing a burst of typing into a small number of cycles (SC-005).
- **Periodic reconciliation** (hourly, and at startup) comparing `(path, size, mtime, content hash)`
  against the index, as a backstop for events FSEvents coalesces or drops under load.
- **Content-hash-keyed chunks** (RES-004) mean a rename or a git checkout that restores identical
  content costs a hash comparison, not a re-embed.

**Tripwires to monitor** (measured limits, recorded so they are not rediscovered):
- Resident vector memory > ~400 MB (≈400k chunks at float16) → evaluate int8 quantisation (RES-005).
- Full rebuild wall-clock > 10 min → expected above ~85k chunks; an accepted breach, see RES-012.
- Search p95 > 250 ms → half the NFR-1 budget consumed; investigate before it becomes a breach.

---

## RES-012 — ⚠️ Measured conflict between NFR-3 and NFR-4

This is the one place where the PRD's targets cannot both be met, and it was found by measurement
rather than argument.

Embedding throughput, mean-pooled `NLContextualEmbedding`, one model instance per worker:

| Workers | Chunks/sec | 30k chunks (~current) | 300k chunks (10× target) |
|---|---|---|---|
| 1 | 53.3 | 9.4 min | 93.8 min |
| 2 | 80.3 | 6.2 min | 62.2 min |
| 4 | 112.2 | 4.5 min | 44.5 min |
| **8** | **140.7** | **3.6 min** ✅ | **35.5 min** ❌ |

Parallelism is strongly sublinear — 8 workers yield 2.6×, not 8× — consistent with the model
executing on the Neural Engine, a shared serial resource that extra CPU threads cannot multiply.

**Consequence**:
- **NFR-3 (< 10 min full rebuild) passes comfortably at current scale**: 3.6 min with 8 workers.
- **NFR-3 fails at the NFR-4 10× design target**: 35.5 min, a 3.5× breach.

**Decision (user-confirmed, 2026-07-21)**: Accept the breach at 10× scale, explicitly, and mitigate
rather than pretend.

1. Embed with a worker pool sized to `activeProcessorCount`, giving 3.6 min today.
2. A full rebuild is the *rare* path. FR-45's incremental route is the common one, and it is
   proportional to what changed, not to vault size.
3. Rebuilds are **resumable and interruptible** (SC-012) and **retrieval stays available during
   them** (NFR-8), so a long rebuild is degraded service, not an outage.
4. Chunk sizing at the top of the 180–220 band minimises chunk count, which is the only lever that
   scales the total linearly.

**Resolved**: the user chose the third option — a slower rebuild at 10× scale is acceptable degraded
behaviour. NFR-3 remains binding at current scale (3.6 min, comfortable) and is understood not to
hold at the NFR-4 design target. A future PRD revision should scope NFR-3's wording accordingly.

---

## RES-013 — PDF handling

**Decision**: PDFKit for the text layer; Vision for scanned pages; OCR only on demand.

- `PDFKit` extracts embedded text (FR-19). Present in SDK, no dependency.
- When a page yields little or no text, fall back to Vision's on-device text recognition (FR-20,
  SC-008). Fully on-device, satisfying C6/C8.
- **OCR is expensive** relative to the NFR-3 budget already strained in RES-012, so it runs at lower
  priority than Markdown indexing and its per-document result is cached by content hash. A scanned
  PDF becomes searchable slightly later than a note — acceptable, because NFR-2's 5 s target is
  about *saved notes*, not bulk PDF import.
- Encrypted, corrupt, or unreadable PDFs are recorded as `ContentQualityIssue` and skipped, never
  failing the run (FR-22, FR-49).

---

## Open questions carried into implementation

| # | Question | Status |
|---|---|---|
| Q1 | Target machine memory | ✅ **Resolved** — 8 GB is a hard floor; float16 ships from day one (RES-000, RES-005) |
| Q2 | RES-012's 10×-scale rebuild breach | ✅ **Resolved** — accepted as degraded behaviour (RES-012) |
| Q3 | Enable Apple Intelligence to make reranking evaluable? | ⚪ Optional, deferred by design (RES-008) |
| Q4 | SC-002 benchmark: 30+ real query/note pairs | 🚫 **Blocking** ranking validation |

Q4 is the only remaining blocker. Per the constitution's Quality Gates, the ranking decisions in
RES-007 and the model choice in RES-002 cannot be *validated* — only defaulted — until it exists.
Note RES-002's measured margins were thin (~0.03), so this is not a formality: the benchmark is what
would reveal if `NLContextualEmbedding` is not actually good enough for SC-002's 80% bar, which is
the single largest product risk in this plan.
