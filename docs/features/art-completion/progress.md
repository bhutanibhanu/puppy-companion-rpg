# art-completion: progress

Plan for `design.md` (pre-approved by the owner for the overnight run). One commit per verified task. Each task runs the bounded suite
groups that its change touches (all four before every commit that touches scenes or assets) and the boot smoke for scenes and assets.

| # | Task | Acceptance | Status |
|---|---|---|---|
| T1 | **OQ-D31 measurement:** a scratch probe in the real game counts the puppy's uncovered picture pixels on every frame of a walk down, up, left and right, and movie-mode captures at actual size on honey wood, rug, grass, paving and the road, for the baseline and candidates C1–C3 | numbers per candidate and direction, frames checked with `frame_check.gd`, recorded in `docs/lanes/art.md` | done (C1 12 px chosen, numbers in art.md) |
| T2 | **OQ-D31 rule:** the chosen visual rule in `assets/actors/dog_visual.gd`; a `tests/art/` test pins it (a dog under a human below it peeks; Cooper at `z_index` 1 does not; no grid, `Body`, facing or `get_rect` change; eased, whole pixels); captures of a walk down, the encounter staging and the homecoming | the pass bar of design §3 met on every frame of the walk down; suite and boot smoke green. **If no candidate passes:** the fallback in design §3, `NEEDS_DECISION` after T3–T8 | done (visual rule passes; no puppy code edited) |
| T3 | **Corgi** sheets (`corgi_red`, `corgi_tricolor`), six poses | contract size, frame counts, mirror rule, own silhouette; previews looked at | done |
| T4 | **Beagle** sheets (`beagle_tricolor`, `beagle_lemon`), six poses | as T3 | done |
| T5 | **Cooper** sheets (`npc_cooper_*`), six poses; `sheets.json` wiring for T3–T5; the tests of design §4; credits; the silhouette comparison, the surfaces check and Cooper beside each breed from the running game | tests green, `PLACEHOLDER` only in the fallback, credits tests green, review images looked at | done |
| T6 | **Tables (OQ-D23):** a table piece with a visible top for both tables | ids, cells, markers, solidity unchanged (`test_props.gd`, `test_tile_variants.gd`), room capture at 2× | done |
| T7 | **Balloons (OQ-D24):** the hand-drawn 12×12 set, `EmoteIcon` position, tests, credits | same ids and interface; captures beside a dog and a person, 3× and a larger integer scale, bubble and balloon together | done |
| T8 | **Docs:** `docs/lanes/art.md` (T1–T7 notes, interfaces), `DECISIONS.md` (D-140+), `OPEN_QUESTIONS.md` (OQ-D23/D24/D25/D31 resolved or updated, OQ-D80+), `DEV_STATUS.md`, `visual-direction.md` | docs true to the diff | todo |
