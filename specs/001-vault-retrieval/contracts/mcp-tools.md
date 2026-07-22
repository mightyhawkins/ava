# Contract — MCP Tool Surface

**Feature**: `specs/001-vault-retrieval` | **Transport**: stdio (JSON-RPC 2.0) via
[`modelcontextprotocol/swift-sdk`](https://github.com/modelcontextprotocol/swift-sdk)
**Consumer**: Claude Code | **Server**: `ava serve` (read-only against both vault and index)

Ten tools. Every one returns the `ResponseEnvelope` shape from
[data-model.md](../data-model.md#response-shaping-entities).

---

## Universal response rules

Apply to **every** tool below — restated once rather than in each contract:

1. **Never error on empty** (FR-36). An empty result set is `{"results": [], "truncated": false}`
   with HTTP-equivalent success. Absence of matches is information.
2. **Always bounded** (FR-35). Responses respect `max_bytes` (default 24,000). When truncating, set
   `truncated: true` and `omitted_count`, and say so in `budget_note`. Never emit unbounded output.
3. **Always disclose degradation** (FR-51). When semantic capability is unavailable, results still
   return from the keyword arm with
   `degraded: {semantic_available: false, reason: "contextual embedding assets not provisioned"}`.
4. **Never disclose excluded content** (FR-8). Excluded notes are absent from `results`, absent from
   `omitted_count`, and unmentioned in `budget_note`. There is no observable difference between "a
   private note exists and was withheld" and "no such note exists".
5. **Never emit note content into errors or logs** (NFR-10).

---

## 1. `ava_search` — the primary tool

Serves FR-23, FR-24, FR-25, FR-26, FR-27, FR-28, FR-29, FR-35, FR-36.

```jsonc
// input
{
  "query":        "string, required — natural language",
  "limit":        "int, default 10, max 50",
  "tags":         ["string"],        // FR-27 filter; hierarchical (#idea matches #idea/product)
  "tags_boost":   ["string"],        // FR-28 ranking signal only — never excludes
  "doc_type":     ["string"],        // FR-29
  "status":       ["string"],        // FR-29
  "path_prefix":  "string",          // FR-29 — a filter the caller supplies, NOT an assumption
                                     //         the system makes about structure (C3)
  "modified_after":  "ISO-8601 date",
  "modified_before": "ISO-8601 date",
  "include_readmes": "bool, default false",   // FR-41 — false EXCLUDES READMEs, does not demote
  "max_bytes":       "int, default 24000"
}
```

```jsonc
// output
{
  "results": [{
    "path": "Projects/Ava/Ranking notes.md",
    "title": "Ranking notes",
    "doc_type": "concept", "status": "draft",
    "tags": ["idea/product", "project/ava"],
    "modified_at": "2026-07-19T09:12:00Z",
    "score": 0.0312,
    "matched_via": "both",                    // semantic | keyword | both
    "is_readme": false,                       // FR-41 — true only in the README-only fallback
    "passages": [{                            // FR-25 — the passage, not just the note
      "text": "Reciprocal rank fusion avoids…",
      "heading_path": "Design / Ranking",
      "byte_start": 4211, "byte_end": 5033,
      "score": 0.0312
    }]
  }],
  "truncated": false, "omitted_count": 0,
  "degraded": {"semantic_available": true}
}
```

**Ranking**: RRF over the dense list, the BM25 list, and (when `tags_boost` is given) the tag list —
see [RES-007](../research.md#res-007--hybrid-fusion-closes-spec-deferred-item-2).

**README handling (FR-41)** is exclusion, not demotion — the two clauses are binary and testable,
whereas a demotion *weight* would be exactly the kind of untunable parameter RES-007 avoids while
the SC-002 benchmark does not yet exist:

- `include_readmes: false` (default) and ≥1 non-README matches → **zero** READMEs in the result set.
- `include_readmes: false` and **only** READMEs match → they are returned rather than an empty set,
  each flagged `is_readme: true`. Returning nothing when a README was the right answer would
  contradict FR-39's "never dead-ends" and Principle VIII.
- `include_readmes: true` → READMEs rank normally, unweighted.

**The `tags` / `tags_boost` split is the contract's expression of FR-27 vs FR-28.** `tags` restricts;
`tags_boost` only reorders. A caller unsure of the vocabulary should use `tags_boost`, so a wrong
guess costs rank rather than returning nothing.

---

## 2. `ava_get_note` — FR-33

```jsonc
{"path": "string, required", "max_bytes": "int, default 100000"}
→ {"path", "title", "doc_type", "status", "tags": [], "frontmatter": {},
   "content": "string", "truncated": bool, "omitted_count": int,
   "links_out": [{"raw_target","resolved_path","resolution"}]}
```

An excluded path returns exactly the same `not_found` result as a nonexistent one (FR-8).

## 3. `ava_list_tags` — FR-30

```jsonc
{"prefix": "string, optional", "limit": "int, default 200"}
→ {"tags": [{"name": "idea/product", "count": 42, "child_count": 3}], "truncated": bool}
```

Counts make the vocabulary discoverable rather than guessable — the intended precursor to a
`tags`-filtered `ava_search`.

## 4. `ava_notes_by_tag` — FR-31

```jsonc
{"tag": "string, required", "include_descendants": "bool, default true", "limit": "int, default 50"}
→ {"results": [{"path","title","doc_type","status","tags","modified_at"}], "truncated", "omitted_count"}
```

## 5. `ava_backlinks` — FR-32

```jsonc
{"path": "string, required", "limit": "int, default 50"}
→ {"results": [{"path","title","link_kind","context_snippet"}], "truncated"}
```

## 6. `ava_folder` — FR-38, FR-39

```jsonc
{"path": "string, required — '' for vault root", "limit": "int, default 50"}
→ {"path", "source": "readme" | "derived",     // FR-39 makes this explicit
   "purpose": "string",
   "key_contents": [{"path","title","note"}],
   "subfolders": [{"path","note_count"}],
   "note_count": int}
```

`source` is the honest signal: `readme` when FR-37's README supplied the purpose, `derived` when it
was synthesised from actual contents. The call **never** returns empty for a real folder (FR-39).

## 7. `ava_vault_map` — FR-40

```jsonc
{"max_depth": "int, default 3", "max_bytes": "int, default 16000"}
→ {"folders": [{"path","purpose","source","note_count","depth"}], "truncated", "omitted_count"}
```

Bounded in both depth and size by construction, per FR-40.

## 8. `ava_writing_style` — FR-34

```jsonc
{}   // no arguments — determinism is the entire point
→ {"path", "content", "truncated"}
   // or {"configured": false, "hint": "set writing_style_path in ~/.config/ava/config.toml"}
```

Deliberately not search-backed: FR-34 exists because a ranked lookup can miss. Absence is a
non-fatal, actionable response, not an error.

## 9. `ava_health` — FR-48, FR-51

```jsonc
{}
→ {"running": true, "last_vault_check": "2026-07-21T21:04:11Z",
   "documents_indexed": 2841, "chunks_indexed": 29104,
   "semantic_capability": "contextual",     // contextual | sentence | none
   "assets_available": true,
   "last_full_rebuild": "2026-07-20T22:41:00Z",
   "index_size_bytes": 214_000_000,
   "pending_queue_depth": 0,
   "degraded": {"semantic_available": true}}
```

## 10. `ava_quality_report` — FR-49

```jsonc
{"kind": ["malformed_frontmatter","unreadable_pdf","unresolved_link","ambiguous_link",
          "missing_metadata","ocr_low_confidence"],
 "limit": "int, default 100"}
→ {"issues": [{"path","kind","detail","detected_at"}], "counts_by_kind": {}, "truncated"}
```

`detail` describes the problem without quoting note content (NFR-10) — "frontmatter is not valid
YAML at line 3", never the line itself.

---

## Tool-selection guidance (ships as MCP tool descriptions)

This is the FR-37/PRD §10 instruction-file content, encoded where Claude Code will actually read it:

| Situation | Tool |
|---|---|
| "What has the user written about X?" | `ava_search` |
| "Where does this belong / what is this area?" | `ava_folder`, then `ava_vault_map` |
| About to write in the user's voice | `ava_writing_style` **first, always** |
| Know the note, need the text | `ava_get_note` |
| Exploring an unfamiliar vocabulary | `ava_list_tags` → `ava_search` with `tags_boost` |
| "What references this?" | `ava_backlinks` |
| Retrieval seems wrong or stale | `ava_health`, then `ava_quality_report` |

---

## Contract tests (one per tool, plus)

- Every tool returns a valid envelope for a query matching nothing (FR-36).
- Every tool honours `max_bytes` and reports truncation honestly (FR-35).
- Every tool omits excluded content with **no observable trace**, verified by diffing responses
  between a vault where the note is excluded and one where it does not exist (FR-8).
- Every tool answers while a full rebuild is in progress (NFR-8).
- Every tool answers with the embedding model forced unavailable, setting `degraded` (FR-51).
- Every tool operates correctly with a vault path containing a space and an apostrophe (SC-014).
