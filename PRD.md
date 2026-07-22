# Product Requirements Document — Local Second Brain Retrieval System

**Status:** v4 — requirements only
**Owner:** Andrew
**Date:** 21 July 2026

Implementation is deliberately out of scope for this document. Architecture, data model, technology selection, and build sequencing are left to the design and specification stage.

---

## 1. Summary

A local retrieval system over an existing Obsidian vault, exposed to Claude Code so it can find and use the user's knowledge by meaning rather than by filename. The vault remains the sole source of truth and is never modified. Everything runs on the user's machine with no network dependency.

The system is deliberately unopinionated about how the vault is organised. It adapts to the user's structure rather than imposing one.

---

## 2. Context

The user maintains a substantial personal and professional knowledge base in Obsidian — journals, concept notes, longform papers in progress, and reference PDFs — and uses Claude Code as the primary tool for writing and research against it. Claude Code can read files but has no way to find the right ones: it must be told where to look, which defeats the purpose of having a second brain.

Two open-source systems were trialled and rejected:

- **Axon** — too opinionated about vault structure and workflow, with a steep learning curve.
- **enquire-mcp** — depends on models sourced from Hugging Face, which the user is not permitted to use in their work environment.

The common failure is that each imposes its own model of how knowledge should be organised, or depends on infrastructure the user cannot adopt. The gap is a retrieval layer that is powerful but structurally invisible: it observes the vault, indexes it well, and never asks the user to change how they work.

---

## 3. Goals

1. Make every note and PDF in the vault findable by meaning, not just by keyword.
2. Give Claude Code a reliable way to orient itself in an unfamiliar area of the vault before reading files.
3. Leave the vault untouched — the system reads, never writes.
4. Reflect changes near-instantly, so the index is never meaningfully behind what the user just wrote.
5. Run entirely on-device.

## 4. Non-goals

- Writing to, reorganising, or migrating the vault.
- Prescribing a folder structure, naming convention, or note taxonomy.
- Replacing Obsidian as the authoring interface.
- Multi-user, multi-device, or synchronised operation.
- Generating content. Generation stays with Claude Code; this system supplies retrieval only.
- Indexing image, audio, or Office file types.

---

## 5. Users and environment

Single user, single machine — an Apple Silicon Mac running current macOS with 16GB RAM. The vault is authored in Obsidian, versioned with Git, and read by Claude Code.

The user is technically competent and comfortable operating a background service, but is constrained from installing third-party binaries or downloading models from public model hubs.

The vault path contains both a space and an apostrophe.

---

## 6. Constraints

| # | Constraint |
|---|---|
| C1 | Only Markdown and PDF files are in scope. Other file types are ignored, not errored on. |
| C2 | Content lives on disk in a standard Obsidian vault. No proprietary storage format. |
| C3 | No assumptions may be made about folder structure. All structural knowledge must come from file content, never from path conventions. |
| C4 | The system is strictly read-only with respect to the vault. |
| C5 | No third-party binaries. Implementation must rest on a single mainstream runtime plus reputable open-source libraries and operating system frameworks. |
| C6 | No model downloads from public model hubs. Semantic capability must come from models supplied with the operating system. |
| C7 | Any derived store must be fully reconstructable from the vault. It is a cache, never a source of truth. |
| C8 | No network calls at runtime. This extends to libraries that fetch assets on first use. |

---

## 7. Functional requirements

### 7.1 Content scope

- **FR-1.** All Markdown and PDF files beneath the vault root are indexed, recursively, regardless of folder structure.
- **FR-2.** Obsidian's own working directories and version control metadata are excluded.
- **FR-3.** Notes are identified by their path within the vault. No identifier is written into any file.
- **FR-4.** Renaming or moving a file preserves its indexed content rather than creating a duplicate.
- **FR-5.** Two notes with identical content at different paths are treated as two distinct notes.

### 7.2 Privacy and exclusion

- **FR-6.** The user can exclude paths from indexing by pattern, using a familiar ignore-file convention at the vault root.
- **FR-7.** A note can exclude itself from indexing by declaring so in its frontmatter.
- **FR-8.** Excluded content is never indexed, never stored in any derived form, and never returned by any query. Its existence is not disclosed.
- **FR-9.** Adding an exclusion purges any previously indexed content matching it.

### 7.3 Metadata and structure

- **FR-10.** Frontmatter is used to describe notes and assist retrieval. Recognised fields include title, type, tags, status, privacy flag, and creation and modification dates. Arbitrary additional fields are retained.
- **FR-11.** A note's `type` is drawn from a controlled vocabulary that the user can extend without a code change.
- **FR-12.** Metadata is optional. Missing values are inferred where cheap — title from the first heading or filename, tags from the note body, dates from the filesystem.
- **FR-13.** Malformed frontmatter never prevents a note from being indexed. The note's body remains fully searchable and the problem is reported.
- **FR-14.** An unrecognised or missing `type` degrades gracefully rather than causing an error.
- **FR-15.** Tags declared in frontmatter and tags used inline in the body are treated as one merged set.
- **FR-16.** Tag detection must not produce false positives from headings, code blocks, or URL fragments.
- **FR-17.** Tags are hierarchical. A note tagged `#idea/product` is also a member of `#idea`.
- **FR-18.** Wiki links and local markdown links between notes are extracted, resolved where possible, and made available as a navigable relationship. Unresolved and ambiguous links are reported rather than silently dropped.

### 7.4 PDFs

- **FR-19.** PDF text content is extracted and indexed alongside markdown.
- **FR-20.** Scanned PDFs with no text layer are made searchable through on-device text recognition.
- **FR-21.** A PDF is independently indexable. An accompanying markdown note carrying frontmatter and tags is optional; where present, its metadata applies to the PDF.
- **FR-22.** PDFs that cannot be read — encrypted, corrupt, or unrecognisable — are reported and skipped, never treated as a failure of the wider indexing run.

### 7.5 Retrieval

- **FR-23.** Search accepts a natural language query and returns relevant content ranked by meaning.
- **FR-24.** Retrieval combines semantic and keyword matching, so that both loosely phrased conceptual queries and exact terms — acronyms, proper nouns, project names — are served well.
- **FR-25.** Results identify the specific relevant passage within a note, not merely the note, so the caller can judge relevance without reading the whole file.
- **FR-26.** Results are grouped by note and accompanied by that note's metadata, so the caller can decide whether to read further.
- **FR-27.** Tags may be supplied as a filter, restricting results to notes carrying them or their descendants.
- **FR-28.** Tags also improve ranking without excluding results, so an imperfect tag guess degrades gracefully rather than returning nothing.
- **FR-29.** Results may be filtered by note type, status, folder path, and date range.
- **FR-30.** The tag vocabulary is discoverable, with usage counts, so tags can be found rather than guessed.
- **FR-31.** Notes are retrievable directly by tag.
- **FR-32.** Notes linking to a given note are retrievable.
- **FR-33.** A single note's full content and metadata are retrievable by path.
- **FR-34.** The user's Writing Style document is retrievable deterministically by name, not through search, so it is never missed when generating content.
- **FR-35.** Responses respect a size budget appropriate to a language model's context, truncating gracefully and reporting what was omitted rather than returning unbounded output.
- **FR-36.** An empty result set is returned as a valid, informative response rather than an error.

### 7.6 Navigation

- **FR-37.** Each folder may contain a README describing its purpose and key contents, with links. These are the system's only source of structural knowledge.
- **FR-38.** A folder's purpose and contents are retrievable in a single call, so Claude Code can orient itself before reading any note.
- **FR-39.** Where a folder has no README, the equivalent call degrades to summarising what the folder actually contains. It never dead-ends.
- **FR-40.** A whole-vault map of folder purposes is retrievable, bounded in depth and size, for broad orientation.
- **FR-41.** README content does not crowd out substantive notes in ordinary search results, but remains searchable when wanted.

### 7.7 Freshness

- **FR-42.** Creating, editing, renaming, or deleting a file in the vault is reflected in search results without user intervention.
- **FR-43.** Indexing continues whether or not Claude Code is running.
- **FR-44.** Continuous editing in Obsidian must not cause continuous re-processing. Indexing settles after the user pauses.
- **FR-45.** Editing part of a long document must not require re-processing the entire document.
- **FR-46.** Bulk changes made outside the editor — a Git pull, a checkout, a large file move — are detected and reconciled automatically, without the user having to remember to run anything.
- **FR-47.** The index can be discarded and fully rebuilt from the vault at any time.

### 7.8 Health and diagnosis

- **FR-48.** The system reports its own health: whether it is running, when it last checked the vault, how much it has indexed, and which semantic capability is active.
- **FR-49.** Content-quality problems are surfaced rather than hidden: notes with malformed or missing metadata, PDFs that could not be read, and links that do not resolve. Since the system cannot repair these itself, visibility is the user's only lever.
- **FR-50.** The system is diagnosable independently of Claude Code.
- **FR-51.** Where semantic capability is degraded or unavailable, the system continues to serve keyword results and says so, rather than failing.

---

## 8. Non-functional requirements

| # | Requirement | Target |
|---|---|---|
| NFR-1 | Search latency | 95th percentile under 500ms. Claude Code chains several searches per task; slower makes exploration feel expensive. |
| NFR-2 | Index freshness | A saved file is searchable within 5 seconds. |
| NFR-3 | Full rebuild | Under 10 minutes for the whole vault, so re-indexing is never something the user avoids. |
| NFR-4 | Scale | A few thousand notes and low hundreds of PDFs today, growing roughly 50% annually. The design must remain sound at ten times current size. |
| NFR-5 | Resource cost | Negligible CPU when the vault is unchanged; memory footprint appropriate to a 16GB machine running other work. |
| NFR-6 | Network | Zero network calls at runtime, demonstrable with networking disabled. |
| NFR-7 | Vault safety | No code path exists that writes to the vault. |
| NFR-8 | Availability | Retrieval remains available while indexing is in progress, and while any single capability is degraded. |
| NFR-9 | Recoverability | No failure mode results in data loss, because the vault is the only source of truth and the index is disposable. |
| NFR-10 | Privacy | No note content leaves the machine or is written to logs. |
| NFR-11 | Operability | The user can install, diagnose, and remove the system without reading source code. |

---

## 9. Acceptance criteria

1. A note saved in Obsidian is returned by a semantic search within 5 seconds, with nothing restarted.
2. A query phrased in the user's own words, sharing no keywords with the target note, returns that note in the top 5 results — measured against a set of at least 30 real query-and-note pairs, passing for at least 80%.
3. A search for a proprietary acronym returns the concept note defining it, confirming exact-term matching has not been sacrificed to semantics.
4. Editing one paragraph of a 5,000-word note does not cause the whole note to be re-processed.
5. Sixty seconds of continuous typing in Obsidian produces a small number of indexing cycles, not one per pause.
6. Given only the folder-level navigation calls, Claude Code identifies the correct folder for a task without reading any note bodies.
7. Discarding the index and rebuilding produces search results functionally identical to the incrementally maintained index.
8. A scanned PDF with no text layer is findable by its content.
9. A note marked private is absent from every response and from any derived store.
10. After a full cycle of file creation, editing, renaming, and deletion, `git status` in the vault reports no changes.
11. The system functions with networking disabled.
12. Interrupting indexing partway and restarting yields a consistent, usable index.
13. The diagnostic command correctly identifies each of: missing configuration, unreadable vault, unavailable semantic capability, and a stopped background service.
14. A vault path containing spaces and apostrophes causes no failures in any operation.

---

## 10. Deliverables beyond the running system

- **A retrieval quality benchmark** — the query-and-note pairs behind acceptance criterion 2. This is the only defence against retrieval quality silently degrading as the system evolves, and it must be built early enough to inform design decisions rather than merely confirm them.
- **A vault-root instruction file** telling Claude Code when to use navigation, search, and the Writing Style document.
- **A README template**, so the navigation layer receives consistent input.
- **An operations runbook** covering installation, first run, and recovery from each failure condition in §7.8.

---

## 11. Deferred to design

The following were considered during requirements gathering and deliberately left open:

1. Whether reranking retrieved results with an on-device language model is worth its latency cost. If offered, it must be opt-in, as it cannot meet NFR-1.
2. How semantic and keyword ranking are combined and weighted.
3. How documents are divided for indexing, and the size of those divisions.
4. Which on-device model provides semantic capability, and the fallback if the preferred one proves unavailable.
