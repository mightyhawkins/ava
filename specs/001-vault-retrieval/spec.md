# Feature Specification: Vault Retrieval

**Feature Directory**: `specs/001-vault-retrieval`

**Feature Branch**: `main` (no feature branch created — the git extension hook is not installed)

**Created**: 2026-07-21

**Status**: Draft

**Input**: `PRD.md` (repo root, v4, 21 July 2026) — the authoritative requirements source. This
specification restates the PRD as testable requirements and adds user-journey structure,
edge cases, entities, and measurable success criteria. It introduces no scope beyond the PRD.

**Traceability**: Requirement identifiers are carried over from the PRD unchanged — FR-1…FR-51,
NFR-1…NFR-11, C1…C8. Success criteria SC-001…SC-014 map one-to-one onto PRD §9 acceptance
criteria 1–14; SC-015…SC-019 derive from PRD §8 non-functional targets. Any identifier in this
spec can be resolved directly against the PRD.

**Governance**: Bound by [the project constitution](../../.specify/memory/constitution.md) v1.0.0.
Principles I–IV are non-negotiable and constrain every requirement below.

---

## User Scenarios & Testing *(mandatory)*

The actor throughout is **Claude Code**, operating on behalf of a single user, against that
user's Obsidian vault. The user is a secondary actor: they author notes in Obsidian, configure
exclusions, and operate the service, but they do not query the system directly in normal use.

Stories are ordered by importance. Each is independently testable and each leaves the system in
a demonstrably more valuable state than the one before it.

### User Story 1 — Find knowledge by meaning (Priority: P1)

Claude Code is asked to work on a topic the user has written about. Rather than being told which
files to open, it issues a natural-language query and receives the specific passages that bear on
the topic, grouped by note and accompanied by enough metadata to decide what to read in full.
Queries phrased in the user's own words find the right notes even when they share no keywords
with them; queries containing an exact term — a proprietary acronym, a project codename, a proper
noun — find the note that defines it.

**Why this priority**: This is the product. Every other story either protects it, keeps it
current, or extends it. Delivered alone against a one-shot index, it already replaces "tell
Claude Code where to look" with "ask Claude Code a question", which is the entire premise.

**Independent Test**: Point the system at a vault, build an index once by hand, and issue queries.
Fully testable with no freshness, navigation, PDF, or diagnostic capability present.

**Acceptance Scenarios**:

1. **Given** an indexed vault, **When** a natural-language query is issued that shares no
   significant keywords with the target note, **Then** the target note appears in the top 5
   results.
2. **Given** an indexed vault containing a note defining a proprietary acronym, **When** that
   acronym is queried, **Then** the defining note is returned, demonstrating exact-term matching
   survives alongside semantic matching.
3. **Given** a query matching a long note, **When** results are returned, **Then** the specific
   relevant passage is identified within the note, not merely the note itself.
4. **Given** results spanning multiple notes, **When** they are returned, **Then** they are
   grouped by note and each carries that note's metadata.
5. **Given** a query matching nothing, **When** it is issued, **Then** an empty but valid and
   informative result is returned — never an error.
6. **Given** a query whose full results would exceed the response size budget, **When** results
   are returned, **Then** they are truncated gracefully and the response states what was omitted.
7. **Given** a vault whose folder names carry no meaning, **When** any query is issued, **Then**
   ranking and results are unaffected by folder naming, proving structural neutrality (C3).
8. **Given** Markdown and PDF files nested at arbitrary depth alongside `.obsidian/`, `.trash/`,
   and `.git/` directories, **When** indexing runs, **Then** every Markdown and PDF file beneath
   the vault root is indexed recursively and nothing inside those working directories is
   (FR-1, FR-2).
9. **Given** two notes with byte-identical content at different paths, **When** either is
   returned, **Then** they are presented as two distinct notes rather than deduplicated (FR-5).

---

### User Story 2 — Nothing private ever surfaces (Priority: P1)

The user marks certain notes and certain paths as off-limits — a private journal, a directory of
client material. Those notes are never indexed, never persisted in any derived form, never
returned, and their existence is never disclosed. Marking something private after it has already
been indexed removes it retroactively.

**Why this priority**: Constitutional (Principle VII), and a precondition for pointing the system
at the user's real vault at all. A search tool that cannot be trusted with a personal knowledge
base will simply not be run against one.

**Independent Test**: Place known-sensitive notes in the vault behind each exclusion mechanism,
index, then attempt to retrieve them by content, by path, by tag, and by inspecting the derived
store directly. Testable without freshness, navigation, or PDF capability.

**Acceptance Scenarios**:

1. **Given** an ignore file at the vault root using a familiar ignore-file convention, **When**
   indexing runs, **Then** no matching file is indexed or stored in any derived form.
2. **Given** a note declaring itself private in its frontmatter, **When** any query is issued,
   **Then** the note is absent from every response.
3. **Given** an excluded note, **When** results are returned that would otherwise have included
   it, **Then** the response makes no reference to its existence — no path, no title, no count, no
   "results withheld" notice.
4. **Given** a note that was previously indexed, **When** an exclusion covering it is added,
   **Then** all previously derived data for that note is purged.
5. **Given** the derived store, **When** it is inspected directly by any means, **Then** no
   content, title, or path of an excluded note is present in it.
6. **Given** any operation at all, **When** logs and error output are inspected, **Then** no note
   content appears in them (NFR-10).

---

### User Story 3 — The index keeps itself current (Priority: P2)

The user writes in Obsidian and the system keeps up without being asked. A note saved moments ago
is searchable. A file renamed keeps its indexed content instead of appearing twice. A Git pull
that rewrites hundreds of files is reconciled without the user remembering to run anything.
Sustained typing does not put the machine under sustained load.

**Why this priority**: Story 1 is usable with a manual rebuild but feels stale and expensive. This
turns it from a tool you remember to refresh into infrastructure you forget about, which is PRD
Goal 4. It is P2 only because Story 1 must exist for it to have anything to keep current.

**Independent Test**: Exercise creation, editing, renaming, deletion, and bulk out-of-editor
change against a running system, measuring both time-to-searchable and processing volume.

**Acceptance Scenarios**:

1. **Given** a running system, **When** a note is saved in Obsidian, **Then** it is returned by a
   semantic search within 5 seconds with nothing restarted.
2. **Given** a running system, **When** a file is renamed or moved, **Then** its indexed content is
   preserved and no duplicate entry is created (FR-4).
3. **Given** a 5,000-word note, **When** a single paragraph is edited, **Then** the whole note is
   not re-processed (FR-45).
4. **Given** sixty seconds of continuous typing, **When** indexing activity is measured, **Then**
   **no more than 5** indexing cycles occur, rather than one per keystroke pause (FR-44).
5. **Given** Claude Code is not running, **When** the vault changes, **Then** indexing still
   occurs (FR-43).
6. **Given** a bulk change made outside the editor — a Git pull, a checkout, a large directory
   move — **When** it completes, **Then** it is detected and reconciled automatically without
   user action (FR-46).
7. **Given** an existing index, **When** it is discarded and fully rebuilt, **Then** search
   results are functionally identical to the incrementally maintained index (FR-47).
8. **Given** indexing is interrupted partway, **When** the system restarts, **Then** the index is
   consistent and usable rather than corrupt.
9. **Given** a full cycle of file creation, editing, renaming, and deletion, **When** `git status`
   is run in the vault, **Then** it reports no changes (NFR-7).

---

### User Story 4 — Orient before reading (Priority: P2)

Claude Code is asked to work in an area of the vault it has never touched. Instead of guessing
from folder names or reading notes at random, it asks what a folder is for and what it contains,
and gets an answer assembled from that folder's README where one exists and from the folder's
actual contents where one does not. A bounded whole-vault map is available for broader
orientation.

**Why this priority**: PRD Goal 2, and the difference between a search box and a knowledge base
that can be explored. It is separable from Story 1 — search works without it — but without it
Claude Code cannot answer "where does this belong?" before it starts.

**Independent Test**: Give Claude Code only the navigation operations, with note-body reading
withheld, and ask it to identify the correct folder for a task.

**Acceptance Scenarios**:

1. **Given** only the folder-level navigation operations, **When** Claude Code is given a task,
   **Then** it identifies the correct folder without reading any note bodies (PRD AC-6).
2. **Given** a folder containing a README, **When** the folder is queried, **Then** its purpose,
   key contents, and links are returned in a single call (FR-38).
3. **Given** a folder containing no README, **When** the folder is queried, **Then** the response
   degrades to a summary of what the folder actually contains and never dead-ends (FR-39).
4. **Given** a whole-vault map request, **When** it is served, **Then** the result is bounded in
   both depth and size (FR-40).
5. **Given** an ordinary search query matching at least one non-README note, **When** results are
   returned, **Then** the default result set contains **zero** READMEs; **and given** the same
   query with `include_readmes` set, **Then** the README is returned, ranked normally (FR-41).
6. **Given** a query that matches READMEs and nothing else, **When** it is issued with default
   options, **Then** the READMEs are returned flagged `is_readme` rather than an empty set, so the
   call never dead-ends (FR-41, FR-39).

---

### User Story 5 — PDFs are first-class (Priority: P2)

Reference papers in the vault are searchable by their content on the same footing as notes,
including scanned papers that carry no text layer. A PDF needs no companion note to be findable;
where a companion note exists, its metadata applies to the PDF.

**Why this priority**: The vault holds low hundreds of reference PDFs that are currently invisible
to retrieval entirely. Separable from Story 1 in that Markdown search stands alone, but the PDFs
represent a whole category of knowledge that is otherwise unreachable.

**Independent Test**: Index a directory of PDFs — text-layer, scanned, encrypted, and corrupt —
and query for content known to be inside them.

**Acceptance Scenarios**:

1. **Given** a PDF with a text layer, **When** its content is queried, **Then** it is returned
   alongside Markdown results (FR-19).
2. **Given** a scanned PDF with no text layer, **When** its content is queried, **Then** it is
   findable via on-device text recognition (FR-20).
3. **Given** a PDF with no companion note, **When** it is indexed, **Then** it is independently
   retrievable (FR-21).
4. **Given** a PDF with a companion Markdown note carrying frontmatter and tags, **When** the PDF
   is returned, **Then** the note's metadata applies to it (FR-21).
5. **Given** an encrypted, corrupt, or unrecognisable PDF, **When** indexing encounters it,
   **Then** it is reported and skipped, and the wider indexing run succeeds (FR-22).

---

### User Story 6 — Navigate by metadata, tags, and links (Priority: P3)

Beyond free-text search, the vault's own structure becomes usable: filter by type, status, folder,
or date; restrict or bias results by tag; discover which tags exist and how heavily they are used;
follow links backwards to find what references a note; fetch a note directly by path; and fetch
the Writing Style document by name so it is never missed.

**Why this priority**: These sharpen and make deterministic what Story 1 already does
approximately. Valuable, but Story 1 delivers the core benefit without them.

**Independent Test**: Against an indexed vault with known tags, types, and links, exercise each
filter and traversal operation and verify the returned set exactly.

**Acceptance Scenarios**:

1. **Given** a note tagged `#idea/product`, **When** results are filtered by `#idea`, **Then** the
   note is included, because tags are hierarchical (FR-17).
2. **Given** tags declared in frontmatter and tags used inline in the body, **When** a note's tags
   are read, **Then** they are presented as one merged set (FR-15).
3. **Given** a note containing headings, fenced code blocks, and URLs containing `#`, **When** tags
   are detected, **Then** no false-positive tags are produced from them (FR-16).
4. **Given** a tag filter that matches nothing, **When** it is supplied as a ranking signal rather
   than a filter, **Then** results still return and an imperfect tag guess degrades gracefully
   (FR-28).
5. **Given** an indexed vault, **When** the tag vocabulary is requested, **Then** tags are returned
   with usage counts so they can be discovered rather than guessed (FR-30).
6. **Given** a note referenced by others via wiki links or local Markdown links, **When** its
   backlinks are requested, **Then** the referencing notes are returned (FR-32).
7. **Given** links that cannot be resolved or that resolve ambiguously, **When** links are
   extracted, **Then** they are reported rather than silently dropped (FR-18).
8. **Given** a note path, **When** the note is requested by path, **Then** its full content and
   metadata are returned (FR-33).
9. **Given** a request for the Writing Style document, **When** it is issued, **Then** the document
   is returned deterministically by name, not via search ranking (FR-34).
10. **Given** filters for type, status, folder path, and date range, **When** each is applied,
    **Then** results are restricted accordingly (FR-29).
11. **Given** a tag, **When** notes are requested directly by that tag rather than by a search
    query, **Then** the notes carrying it and its descendants are returned (FR-31).
12. **Given** a `type` value the system has not seen before, **When** the user adds it to the
    controlled vocabulary, **Then** it is accepted without any code change, and until then a
    note carrying it degrades gracefully rather than erroring (FR-11, FR-14).

---

### User Story 7 — Diagnose and trust the system (Priority: P3)

The user can tell at a glance whether the system is running, how current it is, how much it has
indexed, and which semantic capability is active — without reading source code and without going
through Claude Code. When something in the vault is malformed, the system says so, because
visibility is the user's only lever over content it is forbidden to repair. When semantic
capability is unavailable, retrieval keeps working on keywords and admits the degradation.

**Why this priority**: The system is a background service the user cannot see. Without this it is
untrustworthy in a way that eventually stops it being used. P3 because the first six stories must
exist before there is anything to diagnose.

**Independent Test**: Induce each failure condition deliberately — missing configuration,
unreadable vault, unavailable semantic capability, stopped service — and confirm the diagnostic
output identifies each correctly.

**Acceptance Scenarios**:

1. **Given** a running system, **When** health is requested, **Then** it reports whether it is
   running, when it last checked the vault, how much it has indexed, and which semantic capability
   is active (FR-48).
2. **Given** notes with malformed or missing metadata, unreadable PDFs, and unresolved links,
   **When** content quality is requested, **Then** all three categories are surfaced (FR-49).
3. **Given** Claude Code is not running, **When** diagnostics are run, **Then** they work
   independently of it (FR-50).
4. **Given** semantic capability is degraded or unavailable, **When** a query is issued, **Then**
   keyword results are still served and the degradation is stated rather than the query failing
   (FR-51).
5. **Given** each of missing configuration, unreadable vault, unavailable semantic capability, and
   a stopped background service, **When** diagnostics run, **Then** each is correctly and
   distinctly identified (PRD AC-13).
6. **Given** indexing is in progress, **When** a query is issued, **Then** retrieval remains
   available (NFR-8).
7. **Given** malformed frontmatter in a note, **When** the note is indexed, **Then** its body
   remains fully searchable and the problem is reported (FR-13).

---

### Edge Cases

**Vault and filesystem**

- The vault path contains both a space and an apostrophe — every operation, path handling,
  configuration value, and log line must survive it (PRD AC-14).
- A file changes while it is being read mid-index.
- A file is deleted between discovery and processing.
- A symlink points outside the vault, or forms a cycle within it.
- The vault root is temporarily unreadable or unmounted.
- Two notes have identical content at different paths — these are two distinct notes (FR-5), not a
  deduplication opportunity.
- A file is renamed and edited in the same change.
- A file is renamed into, or out of, an excluded path.

**Content**

- A note with no frontmatter, no headings, and an unhelpful filename — a title must still be
  derived (FR-12).
- Frontmatter that is syntactically malformed, or valid but with unexpected types.
- A `type` value outside the controlled vocabulary, or absent entirely (FR-14).
- A note that is empty, or contains only frontmatter.
- A single note far larger than the response size budget.
- A tag-like string inside a fenced code block, a heading, or a URL fragment (FR-16).
- A wiki link to a note that does not exist, or one whose target name is ambiguous across folders
  (FR-18).
- A folder README that is itself excluded by an ignore rule.
- Non-Markdown, non-PDF files — ignored silently, never errored on (C1).

**PDFs**

- A PDF that is encrypted, corrupt, or not actually a PDF (FR-22).
- A PDF that is very large, or has hundreds of pages.
- A scanned PDF whose text recognition yields poor or empty output.
- A PDF whose companion note is excluded while the PDF itself is not.

**Freshness and lifecycle**

- A Git checkout that rewrites a large fraction of the vault at once (FR-46).
- The service is stopped for days and restarted against a substantially changed vault.
- Indexing is interrupted by shutdown, crash, or kill mid-write (PRD AC-12).
- The derived store is deleted while the service is running.
- Disk fills during indexing.
- The machine sleeps and wakes mid-index.

**Degradation**

- Semantic capability is unavailable at startup, or becomes unavailable mid-session (FR-51).
- A query is issued before the first index has completed (NFR-8).
- Networking is disabled entirely — the system must function unchanged (NFR-6, C8).

---

## Requirements *(mandatory)*

All identifiers below are carried over unchanged from `PRD.md`.

### Constraints (constitutional)

| # | Constraint | Constitution |
|---|---|---|
| C1 | Only Markdown and PDF files are in scope. Other file types MUST be ignored silently, never errored on. | Operating Constraints |
| C2 | Content lives on disk in a standard Obsidian vault. No proprietary storage format for source content. | Operating Constraints |
| C3 | No assumptions may be made about folder structure. All structural knowledge MUST come from file content, never from path conventions. | Principle VI |
| C4 | The system MUST be strictly read-only with respect to the vault. | Principle I ⛔ |
| C5 | No third-party binaries. Implementation MUST rest on a single mainstream runtime plus reputable open-source libraries and OS frameworks. | Principle V |
| C6 | No model downloads from public model hubs. Semantic capability MUST come from models supplied with the operating system. | Principle IV ⛔ |
| C7 | Any derived store MUST be fully reconstructable from the vault. It is a cache, never a source of truth. | Principle II ⛔ |
| C8 | No network calls at runtime, including libraries that fetch assets on first use. | Principle III ⛔ |

### Functional Requirements — Content scope

- **FR-1**: The system MUST index all Markdown and PDF files beneath the vault root, recursively,
  regardless of folder structure.
- **FR-2**: The system MUST exclude Obsidian's own working directories and version control
  metadata from indexing.
- **FR-3**: The system MUST identify notes by their path within the vault, and MUST NOT write any
  identifier into any file.
- **FR-4**: Renaming or moving a file MUST preserve its indexed content rather than creating a
  duplicate.
- **FR-5**: Two notes with identical content at different paths MUST be treated as two distinct
  notes.

### Functional Requirements — Privacy and exclusion

- **FR-6**: The user MUST be able to exclude paths from indexing by pattern, using a familiar
  ignore-file convention at the vault root.
- **FR-7**: A note MUST be able to exclude itself from indexing by declaring so in its frontmatter.
- **FR-8**: Excluded content MUST never be indexed, MUST never be stored in any derived form, MUST
  never be returned by any query, and its existence MUST NOT be disclosed.
- **FR-9**: Adding an exclusion MUST purge any previously indexed content matching it.

### Functional Requirements — Metadata and structure

- **FR-10**: Frontmatter MUST be used to describe notes and assist retrieval. Recognised fields
  MUST include title, type, tags, status, privacy flag, and creation and modification dates.
  Arbitrary additional fields MUST be retained.
- **FR-11**: A note's `type` MUST be drawn from a controlled vocabulary that the user can extend
  without a code change.
- **FR-12**: Metadata MUST be optional. Missing values MUST be inferred where cheap — title from
  the first heading or filename, tags from the note body, dates from the filesystem.
- **FR-13**: Malformed frontmatter MUST NOT prevent a note from being indexed. The note's body MUST
  remain fully searchable and the problem MUST be reported.
- **FR-14**: An unrecognised or missing `type` MUST degrade gracefully rather than causing an error.
- **FR-15**: Tags declared in frontmatter and tags used inline in the body MUST be treated as one
  merged set.
- **FR-16**: Tag detection MUST NOT produce false positives from headings, code blocks, or URL
  fragments.
- **FR-17**: Tags MUST be hierarchical — a note tagged `#idea/product` is also a member of `#idea`.
- **FR-18**: Wiki links and local Markdown links between notes MUST be extracted, resolved where
  possible, and made available as a navigable relationship. Unresolved and ambiguous links MUST be
  reported rather than silently dropped.

### Functional Requirements — PDFs

- **FR-19**: PDF text content MUST be extracted and indexed alongside Markdown.
- **FR-20**: Scanned PDFs with no text layer MUST be made searchable through on-device text
  recognition.
- **FR-21**: A PDF MUST be independently indexable. An accompanying Markdown note carrying
  frontmatter and tags is optional; where present, its metadata MUST apply to the PDF.
- **FR-22**: PDFs that cannot be read — encrypted, corrupt, or unrecognisable — MUST be reported
  and skipped, and MUST NOT be treated as a failure of the wider indexing run.

### Functional Requirements — Retrieval

- **FR-23**: Search MUST accept a natural language query and return relevant content ranked by
  meaning.
- **FR-24**: Retrieval MUST combine semantic and keyword matching, so that both loosely phrased
  conceptual queries and exact terms — acronyms, proper nouns, project names — are served well.
- **FR-25**: Results MUST identify the specific relevant passage within a note, not merely the
  note, so the caller can judge relevance without reading the whole file.
- **FR-26**: Results MUST be grouped by note and accompanied by that note's metadata.
- **FR-27**: Tags MUST be accepted as a filter, restricting results to notes carrying them or their
  descendants.
- **FR-28**: Tags MUST also improve ranking without excluding results, so an imperfect tag guess
  degrades gracefully rather than returning nothing.
- **FR-29**: Results MUST be filterable by note type, status, folder path, and date range.
- **FR-30**: The tag vocabulary MUST be discoverable, with usage counts.
- **FR-31**: Notes MUST be retrievable directly by tag.
- **FR-32**: Notes linking to a given note MUST be retrievable.
- **FR-33**: A single note's full content and metadata MUST be retrievable by path.
- **FR-34**: The user's Writing Style document MUST be retrievable deterministically by name, not
  through search.
- **FR-35**: Responses MUST respect a size budget appropriate to a language model's context,
  truncating gracefully and reporting what was omitted rather than returning unbounded output.
- **FR-36**: An empty result set MUST be returned as a valid, informative response rather than an
  error.

### Functional Requirements — Navigation

- **FR-37**: Each folder MAY contain a README describing its purpose and key contents, with links.
  These MUST be the system's only source of structural knowledge.
- **FR-38**: A folder's purpose and contents MUST be retrievable in a single call.
- **FR-39**: Where a folder has no README, the equivalent call MUST degrade to summarising what the
  folder actually contains. It MUST never dead-end.
- **FR-40**: A whole-vault map of folder purposes MUST be retrievable, bounded in depth and size.
- **FR-41**: README content MUST NOT crowd out substantive notes in ordinary search results, but
  MUST remain searchable when wanted. **Measurable condition**, in two clauses:
  (a) when a search matches at least one non-README note, the default result set MUST contain
  **zero** README documents; (b) when a search matches READMEs only, they MUST be returned rather
  than an empty set, each flagged `is_readme: true`. Setting `include_readmes` ranks READMEs
  normally with no demotion. READMEs remain reachable at all times via folder navigation (FR-38) and
  direct retrieval by path (FR-33).

### Functional Requirements — Freshness

- **FR-42**: Creating, editing, renaming, or deleting a file in the vault MUST be reflected in
  search results without user intervention.
- **FR-43**: Indexing MUST continue whether or not Claude Code is running.
- **FR-44**: Continuous editing in Obsidian MUST NOT cause continuous re-processing. Indexing MUST
  settle after the user pauses.
- **FR-45**: Editing part of a long document MUST NOT require re-processing the entire document.
- **FR-46**: Bulk changes made outside the editor — a Git pull, a checkout, a large file move —
  MUST be detected and reconciled automatically, without the user having to run anything.
- **FR-47**: The index MUST be discardable and fully rebuildable from the vault at any time.

### Functional Requirements — Health and diagnosis

- **FR-48**: The system MUST report its own health: whether it is running, when it last checked the
  vault, how much it has indexed, and which semantic capability is active.
- **FR-49**: Content-quality problems MUST be surfaced rather than hidden: notes with malformed or
  missing metadata, PDFs that could not be read, and links that do not resolve.
- **FR-50**: The system MUST be diagnosable independently of Claude Code.
- **FR-51**: Where semantic capability is degraded or unavailable, the system MUST continue to
  serve keyword results and MUST say so, rather than failing.

### Non-Functional Requirements

| # | Requirement | Target |
|---|---|---|
| NFR-1 | Search latency | 95th percentile under 500ms |
| NFR-2 | Index freshness | A saved file is searchable within 5 seconds |
| NFR-3 | Full rebuild | Under 10 minutes **at current vault size** (≈30k chunks). Explicitly **not** met at the NFR-4 10× target — see Δ2 |
| NFR-4 | Scale | A few thousand notes, low hundreds of PDFs, growing ~50% annually; design must remain sound at 10× current size |
| NFR-5 | Resource cost | Sustained CPU **under 5%** when the vault is unchanged; memory footprint fits an **8GB** machine running other work — see Δ1 |
| NFR-6 | Network | Zero network calls at runtime, demonstrable with networking disabled |
| NFR-7 | Vault safety | No code path exists that writes to the vault |
| NFR-8 | Availability | Retrieval remains available while indexing is in progress, and while any single capability is degraded |
| NFR-9 | Recoverability | No failure mode results in data loss |
| NFR-10 | Privacy | No note content leaves the machine or is written to logs |
| NFR-11 | Operability | The user can install, diagnose, and remove the system without reading source code |

#### Deviations from PRD v4

Requirement IDs are carried from the PRD unchanged, so any target that differs from the PRD must be
recorded here rather than silently overwritten. Both deviations below were confirmed by the user on
2026-07-21 after Phase 0 measurement, and **`PRD.md` should be amended to match at its next
revision**.

| Δ | Requirement | PRD v4 said | Now | Why |
|---|---|---|---|---|
| Δ1 | NFR-5, SC-017 | "appropriate to a 16GB machine" | fits an **8GB** machine | The target machine measures 8GB, not 16GB. User decision: 8GB is a hard floor regardless of the eventual machine. Drives float16 vector storage from day one ([research.md RES-000, RES-005](./research.md)) |
| Δ2 | NFR-3, SC-016 | "under 10 minutes" (unqualified) | under 10 minutes **at current scale only** | Measured embedding throughput is 140.7 chunks/sec at 8 workers — 3.6 min at 30k chunks, but 35.5 min at the NFR-4 10× target. Parallelism is Neural-Engine-bound and sublinear; C6 forbids a faster third-party model. User accepted the shortfall as degraded behaviour ([research.md RES-012](./research.md)) |

### Key Entities

- **Vault**: The root directory of the user's Obsidian knowledge base. The sole source of truth.
  Read-only. Contains Markdown notes, PDFs, folder READMEs, and an ignore file.
- **Document**: An indexable file — either a Markdown note or a PDF. Identified by its path
  relative to the vault root (FR-3). Carries content, metadata, and derived quality issues.
- **Metadata**: Descriptive attributes of a document, drawn from frontmatter where present and
  inferred where absent (FR-10, FR-12). Recognised: title, type, tags, status, privacy flag,
  created date, modified date. Unrecognised fields are retained.
- **Type**: A value from a user-extensible controlled vocabulary classifying a document (FR-11).
  Absent or unrecognised values degrade gracefully.
- **Tag**: A hierarchical label (`#idea/product` implies `#idea`), merged from frontmatter and
  inline body usage (FR-15, FR-17). Has a usage count across the vault (FR-30).
- **Passage**: The specific span within a document that a result points to (FR-25). How documents
  are divided into passages is deferred to design (see below).
- **Link**: A directed relationship from one document to another, extracted from wiki links and
  local Markdown links. May be resolved, unresolved, or ambiguous (FR-18). Traversable in reverse
  as a backlink (FR-32).
- **Folder README**: A document describing a folder's purpose and key contents. The system's only
  source of structural knowledge (FR-37).
- **Exclusion Rule**: A pattern in the vault-root ignore file, or a frontmatter privacy
  declaration, that removes a document from all indexing, storage, and results (FR-6–FR-9).
- **Derived Index**: The entire body of state computed from the vault. Disposable, fully
  reconstructable, never authoritative (C7).
- **Health Report**: Current operational state — running, last vault check, index volume, active
  semantic capability, degradation status (FR-48, FR-51).
- **Content Quality Issue**: A reportable defect found in the vault that the system may not repair
  — malformed frontmatter, unreadable PDF, unresolved or ambiguous link (FR-49).
- **Writing Style Document**: A specific, named document retrievable deterministically rather than
  by search (FR-34).

---

## Out of Scope

Carried from PRD §4. These are explicit non-goals, not deferred work:

- Writing to, reorganising, or migrating the vault.
- Prescribing a folder structure, naming convention, or note taxonomy.
- Replacing Obsidian as the authoring interface.
- Multi-user, multi-device, or synchronised operation.
- Generating content — generation stays with Claude Code; this system supplies retrieval only.
- Indexing image, audio, or Office file types.

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

SC-001 through SC-014 are PRD §9 acceptance criteria 1–14, unchanged.

- **SC-001**: A note saved in Obsidian is returned by a semantic search within 5 seconds, with
  nothing restarted.
- **SC-002**: A query phrased in the user's own words, sharing no keywords with the target note,
  returns that note in the top 5 results — measured against a set of at least 30 real
  query-and-note pairs, passing for at least 80%.
- **SC-003**: A search for a proprietary acronym returns the concept note defining it, confirming
  exact-term matching has not been sacrificed to semantics.
- **SC-004**: Editing one paragraph of a 5,000-word note does not cause the whole note to be
  re-processed.
- **SC-005**: Sixty seconds of continuous typing in Obsidian produces **no more than 5** indexing
  cycles, not one per pause. (The PRD's "a small number" quantified during planning; a ~2s debounce
  yields this — see [research.md RES-011](./research.md).)
- **SC-006**: Given only the folder-level navigation calls, Claude Code identifies the correct
  folder for a task without reading any note bodies.
- **SC-007**: Discarding the index and rebuilding produces search results functionally identical to
  the incrementally maintained index.
- **SC-008**: A scanned PDF with no text layer is findable by its content.
- **SC-009**: A note marked private is absent from every response and from any derived store.
- **SC-010**: After a full cycle of file creation, editing, renaming, and deletion, `git status` in
  the vault reports no changes.
- **SC-011**: The system functions with networking disabled.
- **SC-012**: Interrupting indexing partway and restarting yields a consistent, usable index.
- **SC-013**: The diagnostic command correctly identifies each of: missing configuration,
  unreadable vault, unavailable semantic capability, and a stopped background service.
- **SC-014**: A vault path containing spaces and apostrophes causes no failures in any operation.

Derived from PRD §8:

- **SC-015**: 95% of searches return in under 500ms at current vault size.
- **SC-016**: A full rebuild of the whole vault completes in under 10 minutes **at current vault
  size** (≈3,000 notes / ≈30,000 chunks). This target is deliberately **not** claimed at the NFR-4
  10× design target, where a rebuild is expected to take ~35 minutes — see Δ2. A rebuild exceeding
  10 minutes above ~85,000 chunks is expected behaviour, not a regression.
- **SC-017**: With the vault unchanged, sustained CPU use stays **below 5%** averaged over 10
  minutes, and memory use leaves an **8GB** machine comfortably able to run other work — see Δ1.
  Resident vector memory is `chunks × 1KB` plus a fixed 16MB scan tile: ≈29MB at current scale,
  ≈293MB at 10×.
- **SC-018**: Retrieval answers successfully while a full rebuild is in progress, and while
  semantic capability is unavailable.
- **SC-019**: A user can install, diagnose, and remove the system using the operations runbook
  alone, without reading source code.

---

## Assumptions

Informed defaults adopted where the PRD did not specify. Each is a decision the user can overturn
before planning begins.

1. **Integration surface**: "Exposed to Claude Code" means the retrieval, navigation, and health
   operations are callable by Claude Code as tools. The specific protocol is an implementation
   choice for the plan stage.
2. **Excluded directories (FR-2)**: "Obsidian's own working directories and version control
   metadata" means at minimum `.obsidian/`, `.trash/`, and `.git/`. Dot-directories at the vault
   root are excluded by default.
3. **Ignore-file convention (FR-6)**: "A familiar ignore-file convention" means gitignore-style
   pattern syntax in a single file at the vault root. Reading this file from the vault does not
   violate C4; nothing is written back.
4. **Configuration location**: All configuration the system writes or manages — including the
   extensible `type` vocabulary (FR-11) — lives outside the vault, because the vault is read-only
   (C4). Vocabulary and ignore rules may be *read* from the vault but never written to it.
5. **Writing Style document (FR-34)**: Located by a configured name or path rather than by
   heuristic. If it is absent, the operation returns a clear, non-fatal "not configured" response.
6. **Response size budget (FR-35)**: A single configurable budget applies across all operations.
   Its default value is a design decision.
7. **Retrieval quality benchmark (SC-002)**: The 30+ query-and-note pairs are authored by the user
   against their real vault. The system cannot generate them, and they must exist early enough to
   inform ranking decisions rather than merely confirm them — this is a delivery dependency, not
   only a test artifact. A synthetic harness (`benchmarks/dev-queries.jsonl`, 32 queries over a
   fixture vault) exists to catch *regression* during development; because the same author wrote
   both its notes and its queries it is biased upward by an unknown margin and **does not satisfy
   SC-002**. SC-002 remains open until real pairs exist.
8. **Rename detection (FR-4)**: Content identity is determined from file content, not from
   filesystem rename events, so that renames performed by Git or by bulk tools are handled the
   same way as renames performed in Obsidian.
9. **Latency measurement (NFR-1, SC-015)**: The 500ms p95 target measures a warm, running service.
   First-query-after-start cost is excluded and is instead covered by operability (NFR-11).
10. **Scale baseline (NFR-4)**: "A few thousand notes and low hundreds of PDFs" is taken as
    ~3,000 notes and ~300 PDFs for sizing; the 10× design target is therefore ~30,000 notes and
    ~3,000 PDFs.
11. **Single-writer environment**: One user, one machine, one vault, no concurrent indexers. No
    multi-process coordination beyond what a single background service requires.
12. **PDF text recognition (FR-20)**: On-device text recognition is supplied by the operating
    system, consistent with C6. Its output quality is accepted as-is; the system reports poor
    extraction as a content-quality issue rather than attempting correction.

---

## Deferred to Design

Carried from PRD §11. These are deliberately open and belong to `/speckit-plan`, **not** to
spec-stage clarification. They are recorded here so the plan stage is obliged to close them.

1. Whether reranking retrieved results with an on-device language model is worth its latency cost.
   If offered, it MUST be opt-in, as it cannot meet NFR-1.
2. How semantic and keyword ranking are combined and weighted (FR-24).
3. How documents are divided into passages for indexing, and the size of those divisions
   (FR-25, FR-45).
4. Which on-device model provides semantic capability, and the fallback if the preferred one proves
   unavailable (C6, FR-51).

Per Quality Gates in the constitution, items 2–4 may not be finalised without the SC-002 retrieval
quality benchmark in place.

---

## Dependencies

- An existing Obsidian vault on the local machine, versioned with Git, at a path containing a space
  and an apostrophe.
- Operating-system-supplied semantic and text-recognition capability (C6). If the intended
  capability is unavailable, FR-51 governs behaviour and the fallback is a plan-stage decision.
- The retrieval quality benchmark (PRD §10), authored by the user — see Assumption 7.
- Three further PRD §10 deliverables that depend on this spec but are produced alongside
  implementation: the vault-root instruction file, the README template, and the operations runbook.
