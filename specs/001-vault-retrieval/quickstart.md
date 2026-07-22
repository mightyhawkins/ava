# Quickstart — Validating Vault Retrieval

**Feature**: `specs/001-vault-retrieval` | **Date**: 2026-07-21

How to verify the environment, build, and prove each acceptance criterion. This is a validation and
run guide — implementation lives in `tasks.md` and the source tree.

---

## Prerequisites

```bash
sw_vers && swift --version && sqlite3 --version
```

Required: macOS 26+, Swift 6.2+, Apple Silicon. Command Line Tools are sufficient — full Xcode is
**not** required.

Confirm FTS5 is present in the system SQLite (it was, on the reference machine):

```bash
sqlite3 :memory: "CREATE VIRTUAL TABLE t USING fts5(x); INSERT INTO t VALUES('hello world'); SELECT * FROM t WHERE t MATCH 'hello';"
```

---

## Step 0 — Reproduce the environment measurements

Before building anything, re-run the probes behind [research.md](./research.md). If any result
differs materially on your machine, the corresponding decision needs revisiting **before** code is
written.

```bash
swift -O tools/probes/embedding_quality.swift    # RES-002: model comparison, 256-token ceiling
swift -O tools/probes/vector_search.swift        # RES-005: BLAS scan latency, memory footprint
swift -O tools/probes/fp16_scan.swift            # RES-005: float16 tiled scan vs float32
swift -O tools/probes/embed_throughput.swift     # RES-012: parallel throughput vs NFR-3
```

Expected on the reference machine (Apple M1, 8 GB, macOS 26.1):

| Probe | Expected |
|---|---|
| `NLContextualEmbedding` | dim 512, **maxSequenceLength 256**, `hasAvailableAssets: true` |
| `SystemLanguageModel.default.availability` | `.unavailable(.appleIntelligenceNotEnabled)` |
| fp32 scan, 30k × 512 | ~2.5 ms @ 58.6 MB |
| **fp16 tiled scan, 30k × 512** | **~4.3 ms @ 29.3 MB** (shipping configuration) |
| **fp16 tiled scan, 300k × 512** | **~47.8 ms @ 293 MB** |
| fp32 ↔ fp16 top-score delta | ~0.00001 — far below any reordering threshold |
| Embed throughput, 8 workers | ~140 chunks/sec |

**If `maxSequenceLength` is not 256**, RES-004's chunk sizing is wrong and must be re-derived —
chunks larger than the ceiling are silently truncated by the model, which is an invisible
correctness bug, not a performance one.

---

## Build and install

```bash
swift build -c release
.build/release/ava setup --vault "/path/to/Andrew's Notes/Vault"
.build/release/ava status
```

Register with Claude Code:

```bash
claude mcp add ava -- /usr/local/bin/ava serve
```

---

## Acceptance validation

Each maps to a numbered criterion in [spec.md](./spec.md#measurable-outcomes). All are runnable
against a fixture vault under git.

### SC-001 · freshness within 5 s

```bash
echo "# Widget calibration\nThe torque spec is 4.2 Nm." > "$VAULT/Notes/widget.md"
sleep 5 && ava search "how tight should the widget be" --json | jq '.results[0].path'
```
Expect `Notes/widget.md`. Nothing restarted.

### SC-002 · semantic recall ≥ 80 % @ top-5 — **the gating criterion**

```bash
ava bench --pairs benchmarks/queries.jsonl
```
`queries.jsonl` holds ≥ 30 real query/note pairs authored by the user against their own vault.
Reports top-5 recall; **must be ≥ 0.80**.

> This is the one artifact that cannot be generated. Per the constitution's Quality Gates, the
> ranking decisions in RES-007 stay *defaults* rather than *choices* until this exists — so build it
> early enough to inform design, not merely to confirm it.

**During development**, run the synthetic harness instead:

```bash
ava bench --pairs benchmarks/dev-queries.jsonl \
          --vault "Tests/Fixtures/Andrew's Test Vault (v2)"
```

32 queries over the fixture vault. Use it to answer *"did this change make ranking worse?"* — a
question it answers honestly. Do **not** quote its score as retrieval quality: the same author wrote
both the notes and the queries, so it is biased upward by an unknown margin. See
[benchmarks/README.md](../../benchmarks/README.md).

Four of its rows (`N01`–`N04`) expect **zero** results and are SC-009 in benchmark form — a
non-empty result there is a privacy leak, not a ranking miss.

### SC-003 · exact-term matching survives

```bash
ava search "WBTP" --explain
```
Expect the defining note first, and `--explain` to show the keyword arm carrying it — this is
precisely what the dense arm cannot do.

### SC-004 · partial reprocessing

```bash
ava reindex && ava search "x" --json >/dev/null           # settle
python3 -c "…append one paragraph to a 5000-word note…"
sleep 5 && ava status --json | jq '.last_cycle.chunks_embedded'
```
Expect ≤ 3, not ~30.

### SC-005 · debounce

```bash
tools/test/simulate_typing.sh "$VAULT/Notes/journal.md" 60
ava status --json | jq '.last_60s.index_cycles'
```
Expect a small number (≤ 5), not one per pause.

### SC-006 · orientation without reading notes

Ask Claude Code to identify the right folder for a task using only `ava_folder` and `ava_vault_map`.

### SC-007 · rebuild equivalence

```bash
ava search "…" --json > /tmp/before.json
ava reindex --full
ava search "…" --json > /tmp/after.json
diff <(jq -S '.results[].path' /tmp/before.json) <(jq -S '.results[].path' /tmp/after.json)
```
Expect no diff.

### SC-008 · scanned PDF

Drop a scanned, text-layer-free PDF into the vault; search for a phrase visible only in the page
image. Expect a hit (Vision OCR, RES-013).

### SC-009 · privacy is absolute

```bash
ava search "<phrase unique to the private note>" --json | jq '.results | length'   # expect 0
sqlite3 ~/Library/Application\ Support/ava/index.sqlite \
  "SELECT count(*) FROM chunk WHERE text LIKE '%<phrase>%';"                       # expect 0
sqlite3 … "SELECT count(*) FROM document WHERE path LIKE '%Private%';"             # expect 0
```
The second and third checks are the important ones: filtering at query time would pass the first
and still breach FR-8.

### SC-010 · vault untouched — **the constitutional test**

```bash
cd "$VAULT" && git status --porcelain > /tmp/before.txt
tools/test/vault_lifecycle.sh          # create, edit, rename, delete
cd "$VAULT" && git status --porcelain > /tmp/after.txt
diff /tmp/before.txt /tmp/after.txt && echo "PASS — vault untouched"
```

### SC-011 · offline

```bash
networksetup -setairportpower en0 off
ava reindex --full && ava search "anything"
networksetup -setairportpower en0 on
```
Expect full success. Assets must already be provisioned (RES-003).

### SC-012 · interrupt tolerance

```bash
ava reindex --full & sleep 20 && kill -9 %1
ava status && ava search "anything"      # usable, consistent
ava reindex                              # completes from where it stopped
```

### SC-013 · doctor distinguishes four conditions

```bash
mv ~/.config/ava/config.toml{,.bak};  ava doctor; echo "exit=$?"   # expect 10
# …restore, then chmod 000 the vault                                # expect 11
# …restore, then force assets unavailable                           # expect 12
# …restore, then stop the daemon                                    # expect 13
```

### SC-014 · awkward path

The fixture vault is deliberately named `Andrew's Test Vault (v2)`. Every test above runs against
it; no separate case is needed.

### SC-015 / SC-016 · performance

```bash
ava bench --latency --iterations 200     # expect p95 < 500 ms
time ava reindex --full                  # expect < 10 min at current scale
```

> **Known limit (RES-012):** at the NFR-4 10× design target this takes ~35 min, not < 10. That is a
> measured, accepted breach — see the plan's Complexity Tracking.

---

## Troubleshooting

| Symptom | Check |
|---|---|
| Keyword results only | `ava doctor` → exit 12; contextual assets absent (RES-003) |
| Nothing indexes | `ava doctor` → exit 13; daemon stopped |
| Note missing from results | `ava quality` — malformed frontmatter? Then check exclusion rules |
| Rebuild slower than expected | Confirm the worker pool sized to `activeProcessorCount` (RES-012) |
| Memory growth | Expect `chunks × 1 KB` + 16 MB. Past ~400k chunks (~400 MB) evaluate int8 (RES-005) |
| Full rebuild over 10 min | Expected above ~85k chunks — an accepted breach, not a regression (RES-012) |
