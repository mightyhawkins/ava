# ava — Operations Runbook

> **Status: partial.** This file is a PRD §10 deliverable, completed by T129. Phase 1 (T006)
> established the build and toolchain section below; installation, first run, and per-failure
> recovery arrive with the commands they describe.

---

## Build requirements

| | Required | Verified on |
|---|---|---|
| macOS | 26.0+ | 26.1 (build 25B78) |
| Chip | Apple Silicon | Apple M1, 8 GB |
| Swift | 6.2+ | 6.2 (swiftlang-6.2.0.19.9) |
| Xcode | **not required** | Command Line Tools only |

```bash
swift build          # ~57 s cold, including MCP SDK resolution
swift test           # 5 tests, 3 suites
make lint            # swift-format, strict
```

**Full Xcode is not needed.** This was verified rather than assumed (T006) — the toolchain is
`/Library/Developer/CommandLineTools` and no `/Applications/Xcode*.app` exists on the reference
machine.

### Command Line Tools ship no usable test framework

Discovered during T006 and worth knowing before anyone tries to "simplify" the package manifest:

- **XCTest is absent** from CLT entirely — no `XCTest.swiftmodule` anywhere in the toolchain.
- **The bundled swift-testing is broken.** `Testing.framework` has a complete `.swiftmodule`, but
  its companion `_Testing_Foundation.framework` ships a binary whose `Modules` symlink
  (`→ Versions/Current/Modules`) is dangling. `import Testing` fails with
  `no such module '_Testing_Foundation'` even when given an explicit `-F` search path pointing
  straight at the framework directory.

So `Package.swift` takes **swift-testing as an SPM dependency**. Do not remove it in the belief that
the toolchain provides one — it does not, and the failure only appears at `swift test`, after a
successful `swift build`.

This is a test-only dependency and never reaches a shipped binary. To re-verify:

```bash
nm -a .build/debug/ava | grep -c '7Testing'          # expect 0
nm -a .build/debug/ava-indexd | grep -c '7Testing'   # expect 0
```

See [research.md RES-009](../specs/001-vault-retrieval/research.md) for the full decision.

---

## Re-running the Phase 0 measurements

Every architectural decision in `research.md` rests on a number measured on this machine. If any
result moves materially, the corresponding decision needs revisiting **before** more code lands.

```bash
make probes
```

| Probe | Expected on the reference machine | Guards |
|---|---|---|
| `embedding_quality.swift` | `NLContextualEmbedding` dim 512, **maxSequenceLength 256**, assets available | RES-002, RES-004 |
| `vector_search.swift` | BLAS scan ~2.5 ms @ 30k, ~27 ms @ 300k | RES-005 |
| `fp16_scan.swift` | fp16 tiled ~4.3 ms @ 30k / ~48 ms @ 300k, 29 MB / 293 MB | RES-005 |
| `embed_throughput.swift` | ~140 chunks/sec at 8 workers | RES-012 |

**If `maxSequenceLength` is no longer 256**, stop. Chunk sizing in RES-004 is derived from it, and
text beyond the ceiling is silently ignored by the model — an oversized chunk is partially
unindexed, which is a correctness bug that produces no error.

Apple Intelligence is currently **off** on the reference machine, so
`SystemLanguageModel.default.availability` reports `.unavailable(.appleIntelligenceNotEnabled)` and
reranking (RES-008) cannot be evaluated. Enabling it in System Settings is the only step needed; no
code change is required, as availability is checked at runtime.

---

## Regression harness

```bash
make bench
```

Runs `benchmarks/dev-queries.jsonl` (32 synthetic queries) against the fixture vault. Answers *"did
this change make ranking worse?"* honestly.

**Do not quote its score as retrieval quality.** The same author wrote both the notes and the
queries, so it is biased upward by an unknown margin. `benchmarks/queries.jsonl` — real pairs from a
real vault — is the SC-002 gate, and it does not exist yet. See
[benchmarks/README.md](../benchmarks/README.md).

---

## Installation

*Arrives with T042 (`ava setup`) and T129.*

## Diagnosis

*Arrives with T118 (`ava doctor`) and T129. Exit codes 10–13 map to the four SC-013 conditions.*

## Recovery

*Arrives with T129. The general remedy for any index problem is `ava reindex --full`: the index is a
disposable cache (Constitution Principle II) and the vault is never written to, so rebuilding is
always safe and never loses data.*
