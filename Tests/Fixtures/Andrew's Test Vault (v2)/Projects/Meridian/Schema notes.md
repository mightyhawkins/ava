---
title: Schema notes
type: reference
tags: [project/meridian]
---
Event table is append-only with a monotonic sequence per source. Deletions are
tombstones rather than removals so that replays remain deterministic.
