---
title: Migration plan
type: plan
status: paused
tags: [project/meridian]
---
Move the event pipeline off the legacy queue in three stages: dual-write, then
backfill, then cut reads over. Each stage is independently reversible, which
matters because the backfill is the only irreversible-feeling step and it is
the one most likely to be interrupted.
