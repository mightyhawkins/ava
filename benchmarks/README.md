# Retrieval benchmarks

Two different artifacts with two different jobs. Confusing them would defeat the purpose of both.

| File | Status | Satisfies SC-002? |
|---|---|---|
| `dev-queries.jsonl` | ✅ present — 32 queries | ❌ **No** |
| `queries.jsonl` | 🚫 **absent — this is the blocker** | ✅ Yes, once it exists |

---

## `dev-queries.jsonl` — development regression harness

32 synthetic queries against the synthetic fixture vault at
`Tests/Fixtures/Andrew's Test Vault (v2)/`.

**What it is good for**: detecting *relative* regression. "Did this ranking change make things
worse than the last commit?" is a question it answers honestly, and that is genuinely valuable
during implementation.

**What it is not good for**: any absolute claim about retrieval quality.

The reason is circularity. The same author wrote the notes and the queries, so they share latent
vocabulary and structure that real notes and real queries do not. Every de-biasing measure below was
applied, and the result is still a corpus that is too clean, too internally consistent, and too
well-aligned with its own queries. **The number it produces will be optimistically biased, and the
size of that bias is unknown.**

That matters specifically here: `research.md` RES-002 measured only a **~0.03** discrimination
margin between correct and distractor documents. A benchmark biased upward would conceal precisely
the failure this benchmark exists to detect.

### De-biasing applied

- Notes were written first. Queries were written afterwards from a one-line *intent* label, not from
  the note text.
- Queries are deliberately in a different register: colloquial, vague, question-form, symptom-first,
  and using misremembered or non-technical terminology.
- Content words shared between a query and its target were minimised — Q09
  ("how do I stop kidding myself that I knew it all along" → *Decision journals*) shares none.
- Ambiguity is modelled rather than avoided: Q32 accepts either of two legitimately correct targets,
  because real queries have several right answers and a benchmark that demands one punishes correct
  behaviour.

### Composition

| Probe | Count | Purpose |
|---|---|---|
| `semantic-paraphrase` | 18 | SC-002 core — dense arm |
| `project-recall` | 5 | Recall of decisions and events |
| `exclusion` | 4 | **Negative** — SC-009, must return zero |
| `journal-recall` | 2 | Undated, frontmatter-free notes (FR-12) |
| `exact-term` | 2 | SC-003 + FR-19 — keyword arm |
| `ocr` | 1 | SC-008 — text present only as pixels |

Several queries do double duty, which is deliberate:

- **Q19** targets a note with intentionally malformed frontmatter. If it ranks, FR-13 is proven —
  the body stayed searchable despite unparseable YAML.
- **Q34**'s phrase exists only as pixels; the fixture PDF was verified to contain **zero** text-show
  operators, so a hit proves the Vision OCR path end to end.
- **N01–N04** are SC-009 expressed as queries. Each marker phrase is unique and nonsensical, so a
  non-empty result set is unambiguous proof of a privacy leak with no false-positive risk. These are
  the most valuable rows in the file.

### Schema

```jsonc
{
  "id": "Q01",
  "query": "why does the team keep missing deadlines when everyone is flat out",
  "probes": "semantic-paraphrase",
  "expect": {
    "mode": "any_of",      // any_of | all_of | empty
    "paths": ["Concepts/Utilisation and throughput.md"],
    "within_rank": 5
  },
  "asserts": ["SC-002"],   // criteria this row provides evidence for
  "rationale": "..."       // why this query is a fair test
}
```

`mode: "empty"` rows expect a zero-length result set and carry `excluded_by` instead of paths.

Every `expect.paths` entry is validated against the fixture vault when the file is generated — a
dangling path would fail silently and read as a ranking bug rather than a broken fixture.

---

## `queries.jsonl` — the real SC-002 benchmark

**Does not exist yet, and its absence is the point.**

SC-002 requires *"at least 30 real query-and-note pairs"* measured at ≥80% top-5 recall against the
user's actual vault. Per the constitution's Quality Gates, the ranking decisions in RES-007 and the
model choice in RES-002 remain **defaults rather than validated decisions** until this file exists.

It cannot be synthesised. The queries have to be ones the user actually wanted to run, against notes
they actually wrote, in vocabulary they actually use — including the inconsistent terminology,
abbreviations and half-finished thoughts that make real vaults hard and synthetic ones easy.

Same schema as `dev-queries.jsonl`. When it exists, `ava bench --pairs benchmarks/queries.jsonl`
is the gate.
