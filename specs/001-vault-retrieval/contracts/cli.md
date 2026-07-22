# Contract — CLI Surface

**Feature**: `specs/001-vault-retrieval` | **Binary**: `ava`

Serves FR-50 (diagnosable independently of Claude Code) and NFR-11 (install, diagnose, and remove
without reading source code). The CLI is the user's only direct interface; every failure condition
in FR-48/FR-49 must be reachable from it.

**Text in / text out.** Every command supports `--json` for machine consumption and defaults to
human-readable output. Errors go to stderr, exit codes are meaningful.

---

## `ava setup`

The **only** command permitted to touch the network (RES-003) and the only one that writes outside
the index.

```
ava setup --vault "/Users/andrew/Andrew's Notes/Vault"
```

1. Validates the vault path is readable, is a directory, and survives spaces/apostrophes (SC-014).
2. Writes `~/.config/ava/config.toml`.
3. Checks `NLContextualEmbedding.hasAvailableAssets`. If false, **prompts** before requesting them,
   stating plainly that this step needs network and that nothing afterwards will.
4. Installs the launchd LaunchAgent for `ava-indexd` (FR-43).
5. Triggers the first full index.

`--no-network` skips step 3 entirely and configures the `sentence` fallback (RES-002 rung 2).

## `ava status`

FR-48. Human-readable `ava_health`.

```
ava: running (pid 4821)          semantic: contextual (assets present)
vault: /Users/andrew/Andrew's Notes/Vault
indexed: 2,841 notes · 312 PDFs · 29,104 chunks
last vault check: 3s ago         last full rebuild: 22h ago
index size: 214 MB               queue: idle
```

## `ava doctor`

**SC-013** — must distinguish all four conditions, each with a specific remedy:

| Condition | Exit | Message |
|---|---|---|
| Missing configuration | 10 | "no config at ~/.config/ava/config.toml — run `ava setup`" |
| Unreadable vault | 11 | "vault path not readable: <path>" |
| Unavailable semantic capability | 12 | "contextual embedding assets absent — keyword-only; run `ava setup` with network" |
| Stopped background service | 13 | "ava-indexd not running — run `launchctl kickstart …`" |
| Healthy | 0 | "all checks passed" |

Runs every check and reports **all** failures, rather than exiting at the first. Works with the
daemon stopped and with Claude Code absent (FR-50).

## `ava search <query>`

Diagnostic parity with `ava_search`, so retrieval can be debugged without Claude Code in the loop
(FR-50). `--explain` prints the two ranked input lists and the RRF arithmetic — the tool for
diagnosing "why did this rank there?" and the harness for tuning against the SC-002 benchmark.

## `ava reindex`

```
ava reindex            # incremental reconciliation
ava reindex --full     # discard and rebuild (FR-47)
```

`--full` is safe by construction: the index is disposable (C7) and the vault is untouched. Prints
progress and ETA — with RES-012's measured throughput, a full rebuild is minutes, and the user
deserves to know which minutes.

Interruptible at any point (SC-012). Retrieval keeps answering throughout (NFR-8).

## `ava quality`

FR-49. Human-readable `ava_quality_report`, grouped by kind, with counts. This is the user's only
lever over content the system may not repair, so it is a first-class command rather than a flag.

## `ava serve`

Starts the MCP stdio server. Invoked by Claude Code, not usually by hand.

## `ava uninstall`

NFR-11. Removes the LaunchAgent, the index, and the config. **Prints the vault path and states
explicitly that nothing in it was ever written or will be removed.** Requires confirmation unless
`--yes`.

---

## Exit codes

| Code | Meaning |
|---|---|
| 0 | success |
| 1 | generic failure |
| 2 | usage error |
| 10–13 | `ava doctor` conditions above |
| 20 | vault unreadable during an operation |
| 21 | index corrupt — remedy is always `ava reindex --full` (C7) |

---

## Contract tests

- `ava doctor` distinguishes all four SC-013 conditions, each induced deliberately.
- Every command accepts a vault path containing a space and an apostrophe (SC-014).
- `ava reindex --full` followed by `git status` in the vault reports no changes (SC-010).
- `ava search` returns results with the daemon stopped (index still readable) — FR-50.
- `ava uninstall` leaves the vault byte-identical.
