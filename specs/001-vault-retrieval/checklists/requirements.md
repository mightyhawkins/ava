# Specification Quality Checklist: Vault Retrieval

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-07-21
**Feature**: [spec.md](../spec.md)
**Source of scope**: [PRD.md](../../../PRD.md) v4
**Governance**: [constitution.md](../../../.specify/memory/constitution.md) v1.0.0

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous — with three inherited soft thresholds, see Notes
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Traceability

- [x] All 51 PRD functional requirements (FR-1…FR-51) carried over with identifiers intact
- [x] All 11 PRD non-functional requirements (NFR-1…NFR-11) carried over
- [x] All 8 PRD constraints (C1…C8) carried over and mapped to constitution principles
- [x] All 14 PRD acceptance criteria carried over as SC-001…SC-014
- [x] PRD §4 non-goals carried over as an explicit Out of Scope section
- [x] PRD §11 deferred items recorded as design-stage obligations, not spec-stage gaps
- [x] Every FR-n is exercised by at least one acceptance scenario, edge case, or success criterion

## Validation Results

**Iteration 1** — two gaps found and fixed:

1. *Requirement coverage*: FR-1, FR-2, FR-5, FR-11, and FR-31 had no acceptance scenario. Added
   User Story 1 scenarios 8–9 (recursive indexing and working-directory exclusion; identical
   content at two paths) and User Story 6 scenarios 11–12 (direct retrieval by tag; extending the
   `type` vocabulary without a code change).
2. *Section completeness*: the spec template has no scope-boundary section. Added **Out of Scope**
   (from PRD §4) and **Deferred to Design** (from PRD §11) so that planning cannot mistake a
   deliberate non-goal for an oversight, nor a deferred decision for a settled one.

No further iterations required.

## Notes

**Zero clarification markers, by design.** The PRD is at v4 and leaves no scope-level gap without a
reasonable default. Twelve informed defaults were adopted and are recorded individually in the
spec's **Assumptions** section rather than raised as questions — each is stated so it can be
overturned before planning. The four items in PRD §11 are deliberately deferred to design and were
not treated as spec-stage clarifications.

**Three soft thresholds inherited from the PRD — all now CLOSED** (2026-07-22, during planning).
Each was testable in kind but not in degree; each now has a number or a binary condition:

| Requirement | Soft wording | Resolved to |
|---|---|---|
| FR-44 / SC-005 | "a small number of indexing cycles" | ✅ ≤ 5 indexing cycles per 60s of continuous typing, via ~2s debounce ([quickstart.md](../quickstart.md), RES-011) |
| NFR-5 / SC-017 | "negligible CPU", "appropriate memory footprint" | ✅ Sustained CPU **< 5%** averaged over 10 min (user decision); resident memory `chunks × 1KB` + 16MB, against an **8GB** hard floor (Δ1) |
| FR-41 | README content "does not crowd out" substantive notes | ✅ Two binary clauses: zero READMEs when ≥1 non-README matches; READMEs returned and flagged `is_readme` when they are the only match ([contracts/mcp-tools.md](../contracts/mcp-tools.md)) |

These were not defects in the spec — they were the PRD's own wording, preserved deliberately rather
than invented over, and flagged so planning was obliged to close them. It did.

**Deviations from the PRD** are recorded as Δ1 and Δ2 in the spec's Non-Functional Requirements
section rather than silently overwritten, so requirement IDs remain traceable to PRD v4. `PRD.md`
should be amended to match at its next revision.

**Constitutional coupling.** Constraints C4, C6, C7, and C8 map to non-negotiable constitution
principles I–IV. Per the constitution's Quality Gates, a plan that violates any of them must change
rather than justify itself in a complexity-tracking table.

**Benchmark is a delivery dependency, not just a test.** SC-002 requires 30+ real query-and-note
pairs authored by the user. Per the constitution's Quality Gates and PRD §10, the ranking, chunking,
and model decisions deferred to design cannot be finalised without it. This makes benchmark
authorship an early planning input, not a late verification step.
