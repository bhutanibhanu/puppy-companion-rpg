# QA: dialogue-m1

Newest round on top.

## Round 1 (2026-11-09): verifier SHIP, Codex SHIP, no blockers

Reviewed `08cb528` (`git diff main...HEAD`). The coordinator's own run: suite 307 passed,
0 failed; boot smoke exit 0, no `ERROR` lines. The verifier re-ran both with the same result.
The non-blocking points are logged under "Follow-ups" in `docs/lanes/dialogue.md`. The lane
note's opening-flow example now passes fallback lines (Codex's second point).

### Verifier (Sonnet subagent, isolated context)

**Blockers**
- None. Full diff read. The suite gave 307 passed, 0 failed (exit 0). The boot smoke gave
  exit 0 with no `ERROR` lines.

**Non-blocking issues**
- `dialogue_director.gd:116-118`: `_exit_tree` treats the handler as its own while the UI meta
  holds its id. A non-director handler set later would still be cleared. Unlikely today. Note
  it for npc-m2, or ask core for a handler getter (§6).
- `dialogue_director.gd:200-206`: `ui.choose()` returning -1 at once (a choice already open,
  or empty options) is treated as a player cancel.
- `dialogue_director.gd:152-154, 210-215`: `_running` stays true for one frame after a
  conversation ends on a dismissed line, so a `handle()` call in that frame is dropped with a
  warning.
- `dialogue_director.gd:224-229`: the `_show` lambdas capture `self`. A director freed with an
  undismissable queued line is the same class as the documented same-frame-menu edge.
- `dialogue_db.gd:75-87`: `DirAccess.get_files_at` on `res://data/dialogue/`. Check packed
  builds and the export filter at the exports milestone.
- `dialogue_rules.gd:218-226`: temperament ids are validated only as non-empty strings, so a
  typo silently takes the default branch. Shipped ids match `temperaments.json`.
- Node effects apply on entry, before the line is read (as design §4.2 says). With an
  interruption mid-line the flag is already set. Record it in the lane notes.
- The handoff says 33 files, but the stat shows 34 (fixtures were grouped). Cosmetic.
- Conformance: no `class_name` (D-017), deterministic RefCounted logic (D-014), loader per
  D-027 / ADR-0003, no fifth autoload or `project.godot` edit (D-004), an additive and listed
  `main.gd` contract change (D-031, §6), lane-only paths, `GAME_DESIGN.md` and world scenes
  untouched. The lock behaviour matches `ui.gd`'s documented ordering. No security concerns:
  first-party `res://` JSON only.

**Coverage gaps**
- Director: multi-panel text before a menu (`waited = panels.size() - 1`), a menu leading to
  another menu with text, the director freed mid-line, `choose()` returning -1 at once,
  another dialogue already open when `handle()` runs, and real `InputEvent`s through
  `ui._input`.
- `handle()` returning false for an id skipped by validation, a custom condition run end to
  end through the runner and director, and temperament ids cross-checked against
  `temperaments.json`.

**Verdict:** SHIP

### Codex (`gpt-6-sol`)

**Blockers**
- None found.

**Non-blocking issues**
- Freeing the director in the frame a menu opens can leave an orphaned choice panel and its
  input lock until the player presses a choice key. Disclosed in the handoff.
  (`dialogue_director.gd:256`)
- The proposed opening-flow calls pass no fallback lines. If data fails to load or an id is
  wrong, `UI.play_dialogue` shows nothing. The handoff's "unknown id plays placeholder lines"
  needs that qualification. (`docs/lanes/dialogue.md:75`, `ui.gd:278`) **Fixed in round 1:**
  the example now passes fallback lines and says why.
- The handoff's diff count omits the handoff file itself. "One lock" is imprecise: an open
  menu holds both the dialogue and choice locks.

**Suggested tests**
- Free the director in the exact frame a menu opens, then assert the panel closes and the
  locks clear.
- An opening-flow call with an unknown id and empty fallback lines.
- Check long player and puppy names visually. The panel-length tests count authored
  characters, while the box shows at most three wrapped lines.

**Verdict:** SHIP

**Reasoning:** The implementation matches the approved design and ownership decision, and its
tests mostly exercise behavior through the runner, UI, and real scene instances. No credible
security or untouched-path regression blocker in the static review (Godot was not run, as
instructed).
