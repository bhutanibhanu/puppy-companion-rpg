# Group baseline (T0), branch feat/home-actions at 4eb1f11 (main 400ed28 merged), 2026-12-10

Every group run through `heavy-lease.sh`, 120 s alarm inside, name-verified with `docs/workflow/suite_groups.py verify`.
Seconds are the Godot process only (measured inside the lease; wall time can include waiting for the lease).

| Group | Filters | Methods | Files | Godot secs | Headroom to 120 s |
|---|---|---|---|---|---|
| 1 | puppy npc art audio dialogue world integration core | 1924 | 128 | 90 | 30 |
| 2 | encounter (3 files) | 62 | 3 | 64 | 56 |
| 3 | encounter (21 files) | 357 | 21 | 62 | 58 |
| 4 | tests/opening/ | 159 | 20 | 66 | 54 |
| 5 | tests/day/ | 529 | 29 | 94 | 26 |

Groups 1 and 5 are already the tightest (reflection-m2 grew group 5 from 374 to 529 methods). This lane adds tests to groups 1 (puppy, art, core,
dialogue) and 4 (opening) only.

## Projection and decision

- Group 4 has 54 s of headroom. The new scenarios drive sequences with the actors' tick and the 0.02 s test step time, about 1 to 2 s each; about 25 scenarios
  are planned in `tests/opening/` (about 40 s), which would put it near 105 s: too close.
- Group 1 gains about 40 short pure-logic tests (about 3 s): fine.
- **Decision for now: no split is requested.** New real-time scenarios are kept few (a shared fixture boots Main once per file), and the group seconds are
  re-measured at every commit gate. If group 4 passes about 95 s, the status file asks the coordinator for the minimal split of design section 6 (the new
  `tests/opening/test_home_*` files by full path into a sixth group; exact edits to `docs/workflow/export-check.sh` GROUPS_LIST, the CLAUDE.md commands table,
  README and any pinned group test), never assumed.
- Group 5 (94 s) is reflection-owned growth, not caused by this lane; noted for the coordinator.
