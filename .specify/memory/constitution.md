<!--
SYNC IMPACT REPORT
==================
Version change: 1.0.0 → 2.0.0
Bump rationale: MAJOR. Principle V redefined and elevated to NON-NEGOTIABLE to encode a
                newly-surfaced, externally-imposed hard constraint (C9): the user's work
                environment REMOVES any unauthorized compiled binary from the machine, so
                the delivered system must be interpreted source, never a compiled artifact.
                This reverses the Swift implementation decision (research RES-001) and is
                backward-incompatible with any plan targeting a compiled binary.

Driving change (2026-07-24): user disclosed that unauthorized binaries are deleted, not
merely blocked (Gatekeeper). Only source run by an OS-authorized interpreter is safe.
Proven viable in pure Python stdlib + ctypes against Apple system frameworks.

Modified principles:
  - V. "One Mainstream Runtime, No Third-Party Binaries" (from C5)
       → "Interpreted Source, No Compiled Artifacts" (C5 + new C9), now NON-NEGOTIABLE.

Other changes:
  - Operating Constraints → Target environment RAM corrected 16GB → 8GB (spec Δ1).
  - Quality Gates → non-negotiable set is now I–V (was I–IV).

Downstream artifacts requiring update (the pure-Python replan, pending):
  ⚠ specs/001-vault-retrieval/spec.md — add constraint C9, mapped to Principle V.
  ⚠ specs/001-vault-retrieval/research.md — rewrite RES-001/005/009/013 for Python+ctypes.
  ⚠ specs/001-vault-retrieval/plan.md — new structure; re-run Constitution Check against C9.
  ⚠ specs/001-vault-retrieval/tasks.md — reissue tasks against the Python implementation.
  ✅ .specify/templates/* — Constitution Check derives generically; no edit required.

Follow-up TODOs: none. No placeholders deferred.
-->

# ava Constitution

ava is a local semantic retrieval layer over an existing Obsidian vault, exposed to Claude
Code. This constitution encodes the invariants that make ava adoptable in the user's
environment at all. They are not preferences and not requirements to be traded off against
latency, quality, or convenience. A design that violates any of them is not a worse design;
it is a different product that the user cannot run.

## Core Principles

### I. The Vault Is Read-Only (NON-NEGOTIABLE)

No code path may create, modify, move, delete, or rename any file or directory beneath the
vault root. This includes sidecar files, lock files, caches, identifiers embedded in
frontmatter, and `.DS_Store`-style incidental writes. Vault handles MUST be opened
read-only; write capability MUST NOT exist in the code, rather than merely going unused.
Derived state lives outside the vault, always.

**Rationale**: The vault is the user's only copy of their knowledge and is authored in
Obsidian and versioned in Git. A stray write is invisible until it collides with the user's
own edit or pollutes their history. Verifiable by `git status` in the vault reporting no
changes after any full cycle of ava operation.

### II. The Index Is a Disposable Cache (NON-NEGOTIABLE)

Every byte of derived state MUST be reconstructable from the vault alone. No fact may exist
only in the index. Deleting the entire derived store and rebuilding MUST produce a
functionally identical system. Partial, interrupted, or crashed indexing MUST leave a
consistent and usable index, never a corrupt one requiring manual repair.

**Rationale**: This is what makes every other failure mode survivable — there is no backup
story to get right, no migration to write, and no data-loss scenario, because the only
source of truth is the vault and it is never touched. It also forecloses schema lock-in:
the index format can change freely because rebuilding is always available.

### III. Zero Network at Runtime (NON-NEGOTIABLE)

ava MUST make no network calls during any runtime operation: indexing, retrieval,
diagnostics, or startup. This extends to transitive behaviour — telemetry, update checks,
license pings, and libraries that lazily fetch models, tokenizers, fonts, or other assets on
first use. Any dependency that can fetch at runtime MUST be either eliminated or provably
pinned to on-disk assets. The full system MUST demonstrably function with networking
disabled.

**Rationale**: The user's work environment forbids it, and a first-use fetch buried inside a
dependency fails silently in development and loudly on the user's machine. "It only fetches
once" is still a network call.

### IV. On-Device, OS-Supplied Semantic Capability (NON-NEGOTIABLE)

Semantic capability MUST come from models supplied with the operating system. Models MUST
NOT be downloaded from public model hubs, vendored from them into the repository, or
obtained by any route that originates at such a hub. Vendoring a hub-sourced model to
satisfy Principle III does not satisfy this principle.

**Rationale**: This constraint is precisely why the existing open-source options were
rejected. It is the reason ava is being built. Selecting a hub-sourced model — however
convenient, however much better it benchmarks — reproduces the failure that motivated the
project.

### V. Interpreted Source, No Compiled Artifacts (NON-NEGOTIABLE)

The delivered system MUST be interpreted source, executed by an operating-system-authorized
interpreter. No part of it may be a compiled binary — not ava itself, not any dependency,
not a generated or cached build product. This bars standalone executables, shared libraries
(`.so`, `.dylib`), native extension modules, and any package that ships or builds a compiled
component (for example PyObjC, numpy, pydantic-core, native SDK bridges). Reaching
operating-system frameworks MUST be done from source — via the interpreter's foreign-function
interface against system dylibs — never through a compiled bridge. The runtime dependency set
MUST rest on the interpreter's standard library plus operating-system frameworks; installing
third-party binaries, daemons, database servers, or command-line tools remains prohibited (the
former constraint C5).

**Rationale**: The user's work environment does not merely block an unauthorized binary — it
**removes** it from the machine. A compiled ava, or a dependency carrying a compiled
component, is deleted out from under the user; only source run by an already-authorized
interpreter survives. This is why the implementation is the Python standard library plus a
foreign-function interface to Apple's system frameworks, and why the convenient compiled
bridges are excluded despite their convenience. This principle supersedes the original
choice of a compiled language (research RES-001); a design that produces any compiled
artifact is not a worse design, it is one the user's machine will erase.

### VI. Structure Is Discovered, Not Assumed

All structural knowledge about the vault MUST be derived from file content — frontmatter,
body text, links, and folder README files. No behaviour may depend on folder names, path
conventions, naming schemes, or an assumed taxonomy. ava MUST NOT require the user to
reorganise, rename, or annotate anything in order to work well.

**Rationale**: The rejected alternatives failed by being opinionated about vault structure.
ava's value is that it is structurally invisible: it adapts to how the user already works. A
path-convention dependency is a hidden demand that the user change their vault.

### VII. Privacy and Exclusion Are Absolute

Note content MUST NOT leave the machine and MUST NOT be written to logs, error messages,
crash reports, or diagnostics. Content excluded by ignore-pattern or by frontmatter flag MUST
never be indexed, never persist in any derived form, and never appear in any response — and
its existence MUST NOT be disclosed, including via counts, paths, or "N results withheld"
notices. Adding an exclusion MUST purge any previously derived data matching it.

**Rationale**: A private note that leaks its title, path, or mere existence is still leaked.
Exclusion that only filters at query time leaves content sitting in the index, which
contradicts Principle II's guarantee that the index carries nothing the user has not
sanctioned.

### VIII. Degrade, Never Fail

Partial failure MUST degrade the response, not abort the operation. Specifically: retrieval
MUST remain available while indexing runs and while any single capability is degraded; loss
of semantic capability MUST fall back to keyword results and say so; unreadable, malformed,
or unrecognised inputs MUST be reported and skipped rather than failing the run; empty
results are a valid response, not an error. Every degraded mode MUST be observable through
the health and diagnostic surface.

**Rationale**: ava sits in the middle of the user's writing loop. A hard failure blocks work;
a degraded answer plus an honest explanation does not. Silent degradation is the worse
failure — it erodes trust in every result the system returns.

## Operating Constraints

These bound the solution space but are not principles; they may be revised as the product
evolves without amending the invariants above.

- **Scope**: Markdown and PDF files only. All other file types are ignored silently — never
  errored on, never reported as failures.
- **Storage**: Content lives on disk in a standard Obsidian vault. No proprietary storage
  format for source content.
- **Target environment**: A single user on a single Apple Silicon Mac running current macOS,
  sized against an **8GB** hard floor (spec Δ1). No multi-user, multi-device, or synchronised
  operation. The machine enforces binary-execution policy (see Principle V).
- **Path handling**: The vault path contains both a space and an apostrophe. Every path,
  shell invocation, configuration value, and log line MUST handle this correctly.
- **Scale**: Designs MUST remain sound at ten times the current vault size (a few thousand
  notes, low hundreds of PDFs, growing ~50% annually).

## Quality Gates

- **Constitution check**: Every plan MUST be checked against Principles I–VIII before Phase 0
  research and again after Phase 1 design. Violations of a NON-NEGOTIABLE principle (I–V)
  cannot be justified in a complexity-tracking table; the design MUST change.
- **Retrieval quality benchmark**: The query-and-note pair benchmark MUST exist early enough
  to inform design decisions, not merely to confirm them. It is the only defence against
  retrieval quality silently degrading, and no ranking, chunking, or model decision may be
  finalised without it.
- **Read-only proof**: Vault immutability MUST be verified by test, not by inspection — a
  full create/edit/rename/delete cycle followed by a clean `git status` in the vault.
- **Offline proof**: The system MUST be exercised with networking disabled as a standing
  check, not a one-off.

## Governance

This constitution supersedes all other practices, plans, and conventions in this project.
Where a specification, plan, or task conflicts with it, the constitution wins and the
conflicting artifact MUST be corrected.

**Amendment procedure**: Amendments MUST be made by editing this file, with the version
incremented and the Sync Impact Report at the top updated in the same change. Any amendment
touching Principles I–IV MUST state explicitly what changed in the user's environment or
constraints to justify it, since these were derived from external limits rather than from
engineering preference.

**Versioning policy**: Semantic versioning. MAJOR for removing or redefining a principle in a
backward-incompatible way; MINOR for adding a principle or materially expanding guidance;
PATCH for clarifications and wording.

**Compliance review**: The Constitution Check gate in `plan-template.md` is the enforcement
point. Reviews of plans and implementations MUST verify compliance explicitly rather than
assuming it.

**Version**: 2.0.0 | **Ratified**: 2026-07-21 | **Last Amended**: 2026-07-24
