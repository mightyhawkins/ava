# Phase 1 — Data Model: Vault Retrieval

**Feature**: `specs/001-vault-retrieval` | **Date**: 2026-07-21
**Depends on**: [research.md](./research.md) | **Entities from**: [spec.md](./spec.md#key-entities)

Everything here lives in the **derived index** at `~/Library/Application Support/ava/index.sqlite`,
outside the vault (Constitution Principle I). It is a disposable cache (Principle II): every table
is reconstructable from the vault, and no table is authoritative.

---

## Governing invariants

These hold at every commit boundary and are each covered by a test:

| # | Invariant | Enforces |
|---|---|---|
| INV-1 | No row anywhere derives from an excluded path — exclusion is applied **before** insert, never as a query-time filter | FR-8, Principle VII |
| INV-2 | Every `chunk.text_hash` present in `embedding` or `chunk_fts`, and vice versa — no orphan vectors | C7, SC-007 |
| INV-3 | Dropping the database and rebuilding yields functionally identical retrieval | C7, SC-007 |
| INV-4 | `chunk.token_count ≤ 256` always | RES-004 (model ceiling — larger silently truncates) |
| INV-5 | No `document.path` escapes the vault root after symlink resolution | security, FR-1 |
| INV-6 | Writes to this database occur only in the indexer process; the MCP server opens it read-only | concurrency |

**INV-1 is the subtle one.** Excluded documents are never inserted, so purge (FR-9) is a
`DELETE … WHERE path GLOB ?` rather than a flag flip. There is deliberately **no** table of
excluded paths — storing one would mean the index records the existence of content the user asked
it to forget.

---

## Schema

### `document`

One row per indexed Markdown note or PDF. Identity is the vault-relative path (FR-3).

| Column | Type | Notes |
|---|---|---|
| `id` | INTEGER PK | |
| `path` | TEXT UNIQUE NOT NULL | vault-relative, POSIX separators. Must survive spaces and apostrophes (SC-014) |
| `kind` | TEXT NOT NULL | `markdown` \| `pdf` |
| `content_hash` | TEXT NOT NULL | of raw bytes; drives rename detection (FR-4) |
| `size_bytes` | INTEGER NOT NULL | |
| `mtime` | INTEGER NOT NULL | filesystem, for reconciliation (RES-011) |
| `indexed_at` | INTEGER NOT NULL | |
| `title` | TEXT NOT NULL | frontmatter → first H1 → filename (FR-12) |
| `doc_type` | TEXT | from controlled vocabulary; NULL is legal (FR-14) |
| `status` | TEXT | free-form, filterable (FR-29) |
| `created_at` | INTEGER | frontmatter → filesystem (FR-12) |
| `modified_at` | INTEGER | frontmatter → filesystem (FR-12) |
| `is_readme` | INTEGER NOT NULL | folder README flag; **excludes** from default search results, does not merely demote (FR-41) |
| `frontmatter_json` | TEXT | **all** fields, including unrecognised ones (FR-10) |
| `frontmatter_ok` | INTEGER NOT NULL | 0 when malformed — body still indexed (FR-13) |

Indexes: `path`, `content_hash`, `doc_type`, `status`, `modified_at`, `is_readme`.

**FR-5** (identical content at two paths = two notes) falls out of `path` being the unique key while
`content_hash` is deliberately *not* unique.

**FR-4** (rename preserves content): on a new path whose `content_hash` matches a disappeared path,
update `path` in place. Chunks and embeddings are untouched, so a rename costs no re-embedding.

### `chunk`

The retrievable passage (FR-25). Sized by RES-004.

| Column | Type | Notes |
|---|---|---|
| `id` | INTEGER PK | |
| `document_id` | INTEGER NOT NULL | → `document.id` ON DELETE CASCADE |
| `ordinal` | INTEGER NOT NULL | position within document |
| `byte_start`, `byte_end` | INTEGER NOT NULL | exact span, so results cite real offsets (FR-25) |
| `heading_path` | TEXT | e.g. `Design / Ranking`; gives passages a readable locator |
| `token_count` | INTEGER NOT NULL | **CHECK ≤ 256** (INV-4) |
| `text_hash` | TEXT NOT NULL | content-addressed — the key to FR-45 |
| `text` | TEXT NOT NULL | snippet source for responses |

Unique: `(document_id, ordinal)`. Index: `text_hash`.

**FR-45** (editing part of a long document must not re-process it all): re-chunk the changed
document, then match new chunks against existing rows by `text_hash`. Unchanged hashes keep their
embeddings. Only genuinely new hashes are embedded. For a one-paragraph edit in a 5,000-word note
this is 1–2 chunks out of ~30.

### `embedding`

| Column | Type | Notes |
|---|---|---|
| `text_hash` | TEXT PK | keyed by content, **not** by chunk — identical text anywhere embeds once |
| `model_id` | TEXT NOT NULL | e.g. `NLContextualEmbedding/<uuid>/rev1`; changing it invalidates the table |
| `dim` | INTEGER NOT NULL | 512 |
| `vector` | BLOB NOT NULL | L2-normalised **float16**, 1 KB per vector (RES-005) |

Keying on `text_hash` rather than `chunk_id` means a paragraph duplicated across notes, or restored
by a git checkout, is embedded once. Given RES-012's throughput ceiling, this is a meaningful saving.

At startup the vectors load into one flat contiguous `[Float16]` matrix, scanned in 8,192-vector
tiles that are converted to float32 scratch just in time for BLAS (RES-005). Resident cost is
`chunks × 1 KB` plus a fixed 16 MB tile: **29 MB at current scale, 293 MB at the NFR-4 10× target**,
which is what keeps the system inside the 8 GB floor set in RES-000.

### `chunk_fts` — FTS5 virtual table

```sql
CREATE VIRTUAL TABLE chunk_fts USING fts5(
    text,
    content='chunk',
    content_rowid='id',
    tokenize='unicode61 remove_diacritics 2'
);
```

External-content mode, so text is not stored twice. Queried with `bm25()`. This arm is what
delivers SC-003 (proprietary acronyms), which dense vectors cannot — see RES-006.

### `tag`, `document_tag`

| `tag` | Type | Notes |
|---|---|---|
| `id` | INTEGER PK | |
| `name` | TEXT UNIQUE NOT NULL | full hierarchical name, e.g. `idea/product`, stored without `#` |

`document_tag(document_id, tag_id, source)` where `source` ∈ `frontmatter` | `inline`, composite PK.
The merged set (FR-15) is the distinct union; `source` is retained only for the quality report.

**FR-17** (hierarchy) is a query concern, not a storage one — no closure table:

```sql
WHERE tag.name = :t OR tag.name GLOB :t || '/*'
```

This keeps `#idea` matching `#idea/product` while remaining a single indexed prefix scan.

**FR-16** (no false positives from headings, code blocks, URL fragments) is a parser
responsibility, enforced at extraction: fenced and inline code spans are masked out before tag
scanning, `#` immediately following a non-whitespace character is treated as a URL fragment, and a
`#` at line start followed by a space is a heading.

### `link`

| Column | Type | Notes |
|---|---|---|
| `source_document_id` | INTEGER NOT NULL | → `document.id` ON DELETE CASCADE |
| `target_document_id` | INTEGER | NULL when unresolved |
| `raw_target` | TEXT NOT NULL | as written |
| `kind` | TEXT NOT NULL | `wiki` \| `markdown` |
| `resolution` | TEXT NOT NULL | `resolved` \| `unresolved` \| `ambiguous` |

Index on `target_document_id` — that index *is* backlinks (FR-32).

`unresolved` and `ambiguous` rows are retained rather than dropped, because FR-18 and FR-49 require
reporting them. Ambiguity arises when a bare wiki link name matches files in several folders; since
C3 forbids path-convention tie-breaking, we record ambiguity rather than guess.

### `folder`

| Column | Type | Notes |
|---|---|---|
| `path` | TEXT PK | vault-relative; `''` is the root |
| `readme_document_id` | INTEGER | NULL when absent → triggers FR-39 degradation |
| `child_count`, `note_count` | INTEGER NOT NULL | precomputed for the FR-39 fallback summary |

Per FR-37, a folder README is the **only** source of structural knowledge. When
`readme_document_id` is NULL the navigation call synthesises a summary from actual contents — it
never dead-ends.

### `quality_issue`

| Column | Type | Notes |
|---|---|---|
| `id` | INTEGER PK | |
| `path` | TEXT NOT NULL | may reference a document that failed to index |
| `kind` | TEXT NOT NULL | `malformed_frontmatter` \| `missing_metadata` \| `unreadable_pdf` \| `unresolved_link` \| `ambiguous_link` \| `ocr_low_confidence` |
| `detail` | TEXT | **must not contain note content** (NFR-10) |
| `detected_at` | INTEGER NOT NULL | |

Serves FR-49. The `detail` restriction matters: a diagnostic that quotes the malformed frontmatter
would write note content into a report, breaching NFR-10.

### `index_meta`

Key/value: `schema_version`, `model_id`, `fsevents_last_id` (the FR-46 replay cursor),
`last_full_rebuild_at`, `last_reconcile_at`, `vault_path`, `embedding_precision`.

`fsevents_last_id` is what makes FR-46 work without user action — see RES-011.

---

## Document lifecycle

```
                    ┌─────────────────────────────────────────┐
                    │            discovered (FSEvents          │
                    │            or reconciliation scan)       │
                    └────────────────────┬────────────────────┘
                                         ▼
                              ┌──────────────────┐
                              │ exclusion check  │──── excluded ──► purge any existing rows,
                              └────────┬─────────┘                  insert nothing  (FR-8, FR-9)
                                       ▼
                          ┌────────────────────────┐
                          │ content_hash unchanged?│── yes ──► touch mtime only, done
                          └────────────┬───────────┘
                                       ▼ no
                     ┌─────────────────────────────────┐
                     │ hash matches a vanished path?   │── yes ──► rename in place (FR-4)
                     └─────────────────┬───────────────┘
                                       ▼ no
                     parse ──► chunk ──► diff chunk hashes (FR-45)
                                       │
                          ┌────────────┴────────────┐
                          ▼                         ▼
                  unchanged hashes           new hashes → embed (worker pool)
                  keep embeddings                     │
                          └────────────┬──────────────┘
                                       ▼
                     upsert document, chunks, FTS, tags, links   ← single transaction
                                       ▼
                                    indexed
```

Every transition is one SQLite transaction, which is what gives SC-012 (interrupt mid-index,
restart, get a consistent index). A crash rolls back to the last committed document; the
reconciliation scan then re-discovers the incomplete one.

**Deletion**: document row removed, cascading to chunks, tags, links. Embeddings are *not* cascaded
— they are keyed by `text_hash` and may be shared. A periodic sweep removes embeddings with no
referencing chunk.

---

## Response-shaping entities

Not persisted; assembled per call. Included because they are the contract surface.

**`SearchResult`** — grouped by note (FR-26):
- `path`, `title`, `doc_type`, `status`, `tags[]`, `modified_at`
- `passages[]`: `{ text, heading_path, byte_start, byte_end, score }` (FR-25)
- `score`, `matched_via`: `semantic` | `keyword` | `both` — makes hybrid behaviour legible
- `is_readme`: bool — `true` only in FR-41's README-only fallback, so the caller can tell a
  structural answer from a substantive one

**`ResponseEnvelope`** — every tool returns this (FR-35, FR-36):
- `results[]` (may be empty — an empty set is valid, not an error, FR-36)
- `truncated`: bool, `omitted_count`: int, `budget_note`: string
- `degraded`: `{ semantic_available: bool, reason: string? }` (FR-51)

**`HealthReport`** (FR-48): `running`, `last_vault_check`, `documents_indexed`, `chunks_indexed`,
`semantic_capability` (`contextual` | `sentence` | `none`), `assets_available`, `last_full_rebuild`,
`index_size_bytes`, `pending_queue_depth`.

---

## Requirement coverage

| Requirement | Mechanism |
|---|---|
| FR-3 identity by path | `document.path` UNIQUE; no ID written to any file |
| FR-4 rename preserves content | `content_hash` match against vanished path |
| FR-5 duplicates distinct | `path` unique, `content_hash` not |
| FR-8 exclusion absolute | INV-1 — filtered before insert; no excluded-path table |
| FR-9 purge on exclusion | `DELETE … WHERE path GLOB` |
| FR-10 arbitrary fields retained | `frontmatter_json` |
| FR-13 malformed frontmatter | `frontmatter_ok = 0`, body still chunked, `quality_issue` row |
| FR-15 merged tags | `document_tag` union over `source` |
| FR-16 no false-positive tags | code-span masking at parse |
| FR-17 hierarchy | `GLOB name || '/*'` |
| FR-18 link reporting | `resolution` retained, not dropped |
| FR-25 passage identification | `chunk.byte_start/byte_end/heading_path` |
| FR-30 tag counts | `COUNT(*)` over `document_tag` |
| FR-32 backlinks | index on `link.target_document_id` |
| FR-41 README demotion | `document.is_readme` as a ranking feature |
| FR-45 partial reprocessing | `chunk.text_hash` diffing |
| FR-46 bulk change | `index_meta.fsevents_last_id` replay |
| FR-47 rebuild | drop file, re-run — no migration path needed |
| FR-49 quality surface | `quality_issue` |
| NFR-10 no content in logs | `quality_issue.detail` excludes content |
