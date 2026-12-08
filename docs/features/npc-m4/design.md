# npc-m4: Mrs. Wilson, the neighbor's brief petting scene

Plan alignment: mvp-plan @ e38cbf6 · serves AC-10 (and AC-1, AC-2 indirectly) · beats 2 · pending: none (PD-2 not taken)

Approved scope: coordination request R3 (`/Users/ray/dev/puppy-companion-coordination/req-R3-npc-m4-scope.md`) and the
reviewer's binding conditions (reply R3). Owner authorization (overnight): this design and the plan are approved as written within
that scope; any material scope or gameplay-rule deviation stops the lane (NEEDS_DECISION).

Sources: mvp-plan §3 beat 2, §4 "Neighbor", §5, §7 #9, §9, AC-10; spec 03 §2 (cast), §4-§5 (memory, boundaries), §6-§7
(routine, conversations), §9 (Mrs. Wilson and her example), §10 (puppy reactions), §14; spec 06 §1, §3 (rewards, no farming); spec 08
(temperament is presentation, never success); `docs/lanes/npc.md` (npc-m2 API, npc-m3 "For other lanes"); `docs/lanes/puppy.md`
(`react`, recognition subjects); `docs/lanes/world.md` (waypoints); `docs/lanes/art.md` T14 (her sheets, id `mrs_wilson`).

## 1. Goal

On the walk to the park the player meets **Mrs. Wilson**, a friendly neighbor with no dog. She notices the puppy and asks to pet it.
The player answers in one of three ways (let her approach slowly, ask her to let the puppy sniff first, politely decline). The puppy
responds in its own style (temperament) and as readily as its current state allows (Stress, Confidence). She remembers how it went:
meeting her again in the same outing gives one short line about it, and she never asks again after the answer. A comfortable
petting may raise Bond and Confidence by 1 each, once. Declining, or a puppy that would rather not be touched, is a respected,
valid outcome: no failure framing, no concern, no stat change.

## 2. Player experience (beat 2)

1. She walks a short routine on the street near her house: **watering the plants** in front of her porch, then a **short walk**
   across to the sidewalk beside the park gate, where she looks around, then back (§6).
2. Coming within 2 cells: she turns and shows a bubble, `"Oh! Hello there, little one."` (the normal NPC notice, cooldown 8 s,
   contextual E cue, unchanged systems).
3. E on her: `"Oh, aren't you precious! May I pet your puppy?"` with three choices:
   - **"Sure. Please go slowly."** (`approach_slowly`)
   - **"Could you let it sniff your hand first?"** (`sniff_first`)
   - **"Sorry, not today. It's still settling in."** (`decline`)
   Esc (cancel) = "no answer yet": she says `"Oh, of course. Another time, perhaps!"` and nothing is recorded (§5.4).
4. The choice resolves at once (§4): the puppy shows an emote over its head (§4.3) and a short narration line describes what it does
   in its temperament's style, then she answers in one or two lines. The dialogue closes, the lock is released, she resumes her
   routine after the usual short pause and a fresh cooldown.
5. Talking to her again (same visit, or after going home and coming back): one short remembered line, no question, no stat change.
   Her notice bubble becomes `"Hello again, you two!"`.

All wording is provisional, handcrafted, marked `_provisional` for the owner and design team (spec 01 §8). No `{puppy}` /
`{player}` tokens and no learned names: she never asks the name, so no `learned_*` tag exists (reviewer condition). Narration
says "your puppy" / "it".

## 3. Architecture (npc lane only)

| Piece | Kind | Role |
|---|---|---|
| `data/npcs/mrs_wilson.json` | NPC def (NpcDB) | id `mrs_wilson`, name `Mrs. Wilson`, scene `neighborhood`, `dialogue_id` `npc.mrs_wilson`, fallback `lines`, `notice_bubble`, `repeat_notice_bubble`, `step_time_s` 0.30, route (§6), routine numbers (Emma's). Art resolves by id (art T14), no art change. |
| `data/npcs/dialogue/mrs_wilson.json` | dialogue `npc.mrs_wilson` | Loaded by npc-m3's wiring with no code. Variants, the question, the three choices, the narration and replies, the repeat lines (§5). |
| `data/npcs/petting/mrs_wilson.json` | petting rules (new folder, not read by NpcDB or the dialogue loader) | The scene's deterministic rule table: event id, comfort lines, per-choice outcome records, reward, emotes per temperament (§4). |
| `scripts/npc/npc_petting.gd` | RefCounted, D-027 loader + pure rules | Loads and validates the rule files; `resolve(npc_id, choice, puppy) -> result` (pure); `perform(memory, state, npc_id, choice) -> result` (record once, then reward only if recorded); static `register(rules, memory, petting, presenter)` adds the dialogue effect `npc_petting`. |
| `scripts/npc/npc_memory_wiring.gd` | existing Node (npc-m3) | Additive: also loads the petting rules and registers `npc_petting` on the same rules before the DB loads; its presenter calls `react(kind)` on Main's puppy; sets `repeat_notice_bubble` for an NPC whose petting event is completed (one frame after a scene change, and right after the record). Emma's paths unchanged. |

No change to `scripts/core/`, `main.gd`, `project.godot`, the dialogue lane, the puppy lane, the encounter or the world map. No new
autoload, no new Events signal, no new puppy logic (the existing `DogController.react(kind)` only).

## 4. The rules (`npc_petting.gd` + `data/npcs/petting/mrs_wilson.json`)

### 4.1 Comfort (current state decides readiness; deterministic, no RNG, no breed)

`comfortable = stress < stress_uneasy_at AND confidence >= choice.min_confidence`, read from `GameState.puppy` at the moment the
choice is made. Provisional numbers (A-100), chosen to match the puppy lane's own lines:

| Choice | Comfortable when | Otherwise |
|---|---|---|
| `approach_slowly` | Stress < 50 and Confidence >= 40 (the puppy's discovery "go" line) | the puppy avoids the petting |
| `sniff_first` | Stress < 50 and Confidence >= 30 (letting the puppy decide helps a less confident one) | the puppy avoids the petting |
| `decline` | n/a (no contact) | n/a |

Stress 50 is the puppy lane's `stress_high` (when it shows `...` and stays close). Temperament is **not** an input to comfort
(spec 08 §2): two puppies with the same stats get the same outcome whatever their temperament or breed.

### 4.2 Outcomes and the memory record (published for day-flow, §8)

One interaction per outing/new game, stable persisted `event_id` **`mrs_wilson_petting`** (stored in her record's `completed`, so it
does not reset on a new visit, a scene re-entry or a new NpcActor instance):

| Outcome id | When | tone | tags | familiarity `mrs_wilson` | Stats |
|---|---|---|---|---|---|
| `petted_slowly` | approach_slowly, comfortable | positive | `puppy_enjoyed_petting`, `asked_to_go_slowly` | comfortable | bond +1, confidence +1 |
| `petted_after_sniff` | sniff_first, comfortable | positive | `puppy_enjoyed_petting`, `let_puppy_sniff_first` | comfortable | bond +1, confidence +1 |
| `puppy_avoided_petting` | approach_slowly or sniff_first, not comfortable | calm | `puppy_avoided_petting`, plus `asked_to_go_slowly` or `let_puppy_sniff_first` | met | none |
| `declined_politely` | decline | calm | `petting_declined_politely` | (no change) | none |

Never a `concern` (a boundary or an avoided touch is not distress, spec 03 §5, reviewer condition). `met` / `met_player` /
`acquaintance` come from npc-m3's wiring when the conversation ends (and `record_interaction` never lowers anything).

### 4.3 Presentation (temperament decides the style only)

The emote shown through `DogController.react(kind)` at the moment of the choice, from the rule file (validated against
`BehaviorData.DOG_EMOTE_KINDS`):

| | curious | cautious | playful | other / unknown |
|---|---|---|---|---|
| comfortable | `curious` (sniffs all over) | `happy` (after a small hesitation, in the text) | `excited` | `happy` |
| not comfortable | `uneasy` | `uneasy` | `uneasy` | `uneasy` |
| decline | none | none | none | none |

The narration line after the choice is chosen in the dialogue data by `{temperament}` and the recorded outcome (6 lines: 3
temperaments x comfortable / not, plus a fallback for an unknown temperament). Her reply depends on the outcome.

### 4.4 `perform` order (exactly once)

1. Validate the npc id and choice; resolve (pure).
2. `memory.record_interaction(npc_id, {event_id, outcome, tone, tags, familiarity})`. NpcMemory is all-or-nothing and idempotent by
   `event_id`.
3. Only if step 2 returned true: apply the reward with `state.puppy.apply(reward)` (comfortable outcomes only), then call the
   presenter with the result (the emote). A repeat, a replay, an interrupted-then-retried talk, or a rejected record changes no stat
   and shows nothing.
Result: `{ok, applied, outcome, tone, comfortable, emote, stats: {actual changes}}`.

The reward is validated at load: keys only `bond` / `confidence`, each a number in (0, 1] (the approved ceiling, reviewer
condition), applied only to positive outcomes.

## 5. Dialogue `npc.mrs_wilson` (data, provisional wording)

### 5.1 Variants (npc-m2 `select_variant`: exactly one is true at a time)

| Variant | Start node |
|---|---|
| `outcome` = `petted_slowly` / `petted_after_sniff` | `repeat_enjoyed` ("Hello again, you two! Thank you for letting me say hello earlier. Such soft ears!") |
| `outcome` = `puppy_avoided_petting` | `repeat_avoided` ("Hello again! I'll just wave from here. Some little ones like to take their time.") |
| `outcome` = `declined_politely` | `repeat_declined` ("Hello again, you two! Enjoy your walk.") |
| any other `outcome` (catch-all) | `repeat_declined` |
| `met` (talked before, never answered) | `ask_again` ("Oh, hello again! May I pet your puppy now?", the same three choices) |
| default (first meeting) | `ask` |

None of the repeat lines asks anything or records anything (no stat, no effect).

### 5.2 The question

`ask` / `ask_again`: her line plus the three choices, `cancel_next: "not_now"`. Each choice has one effect,
`{"npc_petting": {"npc": "mrs_wilson", "choice": "<id>"}}`, and a conditional `next` on the recorded outcome
(`{"npc": "mrs_wilson", "variant": "outcome", "outcome": ...}`) and temperament, ending at a generic closing line if nothing matches
(only possible if the record was rejected, which the variants already prevent).

### 5.3 Wording rules

Specs 02, 03 and the npc-m3 tone note: no numbers, ratings or safety labels; nothing blames the player or the puppy; declining and a
puppy that holds back are treated as reasonable ("Quite right. Little ones should get to decide."); brief (at most 2 panels per
node).

### 5.4 Interruption and retry

- Esc on the question: `not_now`, nothing recorded, no stat. `met` is still recorded when the talk ends, so the next talk starts at
  `ask_again`. This is the retry path, not a decline (A-102).
- The dialogue director ending a talk early (UI or director leaving the tree): effects already applied stay; nothing applies twice.
  If it ended before a choice, nothing was recorded and the next talk asks again; if after, the next talk plays the repeat line.
- Scene changes cannot happen mid-talk (the dialogue lock stops doors); the memory lives in `GameState.npcs`, which survives scene
  changes (07 §1: no player-facing save).

## 6. Her routine (reduced to the street map, no map change)

The neighborhood has exactly two waypoint markers near her house (world lane contract, `tests/world/test_waypoints.gd` pins the
eight names, so a new marker would be a world-lane change; not needed):

```json
"route": [
  {"marker": "waypoint:porch_plants",  "wait_s": 6.0, "activity": "stand", "face": "up"},
  {"marker": "waypoint:sidewalk_park", "wait_s": 4.0, "activity": "look_around"}
]
```

`waypoint:porch_plants` (14,7) is in front of her porch plants (watering, facing them). `waypoint:sidewalk_park` (12,12) is on the
south sidewalk beside the park gate, which is on the player's route. The porch sit is not representable without a porch marker
(D-162, follow-up OQ-D100). She shares `sidewalk_park` with Emma's sidewalk stop: the existing blocked rules (wait, retry, re-plan,
skip) handle a taken cell without pushing or overlapping. The gate cells (10,13), (11,13), the door and the spawn are never her
waypoints. `step_time_s` 0.30 and `notice_radius` 2 as Emma (A-016, A-021).

## 7. Acceptance and tests (all in `tests/npc/`)

| Test file | Covers |
|---|---|
| `test_npc_petting.gd` (loader and `resolve` half) | Loader: the real file loads with no error; every malformed field is an error naming file and field and the file is skipped whole; a reward over the ceiling or on another stat is rejected. `resolve`: each choice at comfortable and uneasy states (stress line, confidence line, both boundaries); all three temperaments give the same outcome for the same stats and different emotes; unknown temperament falls back; decline never touches stats. Determinism. |
| `test_npc_petting.gd` (the `perform` and `register` half; built in one file with the loader tests) | `perform`: records once (`interactions` 1, `completed` has the event), reward applied once (+1/+1 from 50/50; clamped at 100), the second call is a no-op with no stat change; decline and uneasy change no stat; no concern ever; presenter called exactly once with the emote; a rejected record applies nothing. `register`: atomic, validator errors for a bad body. |
| `test_mrs_wilson_dialogue.gd` | Through a real `DialogueRunner` on the wiring's DB: every choice x {comfortable, uneasy} x {curious, cautious, playful} plays to the end with the expected narration and reply; Esc records nothing and the next start is `ask_again`; each outcome's repeat line, with no choices and no stat change; content rules (no tokens, `_provisional`, every node reachable). Emma's dialogue still loads beside it. |
| `test_npc_petting_wiring.gd` | The wiring registers `npc_petting`, the presenter reacts once, the repeat bubble (T4). |
| `test_mrs_wilson_def.gd` | Her def loads in NpcDB; the route resolves on the real neighborhood map to (14,7) and (12,12); the art mapping has `mrs_wilson`; Emma still loads. |
| `test_mrs_wilson_integration.gd` | The real boot path (real Main, real router and UI injected, real map, her and Emma's routines running), real keys: walk to her, E, each of the three choices; the dialogue closes, no input lock remains, the puppy's emote is the expected one, her routine resumes (moves again), the second E gives the remembered line and records nothing; stats change once; a scene round trip (to the house and back) keeps the record, sets the repeat bubble, and a third talk still gives the remembered line; Esc then retry; Emma and Cooper still spawn and the park gate and house door stay reachable while she stands at either waypoint. |

Plus: all four suite groups pass with discovery counts, the boot smoke is clean, and a movie-mode capture of the real scene
(`docs/workflow/seeing-the-game.md`, frame_check OK), reported as scripted evidence (a probe drives keys; the first frames skipped).

## 8. Published for day-flow (in `docs/lanes/npc.md`)

Read through `NpcMemory` only: `get_record("mrs_wilson")`, `has_met`, `get_last_outcome("mrs_wilson")` -> `{id, tone}`,
`has_tag(...)`, `get_familiarity("mrs_wilson", "mrs_wilson")`. Event id `mrs_wilson_petting` in `completed`. Outcome ids, tags and
familiarity as in §4.2, with their meanings: what the player did (`asked_to_go_slowly`, `let_puppy_sniff_first`,
`petting_declined_politely`), how the puppy responded (`puppy_enjoyed_petting`, `puppy_avoided_petting`). Absent record = never met.

## 9. Decisions, assumptions, questions (reserved ids)

- **D-160** Mrs. Wilson's scene: rules data + `npc_petting` effect registered by the wiring; record once, reward only if recorded.
- **D-161** The wiring sets `repeat_notice_bubble` for an NPC whose petting event is completed (Emma's path unchanged).
- **D-162** Her route uses only the two existing markers (porch plants, sidewalk by the park gate); no map change.
- **A-100** Comfort lines (Stress < 50; Confidence >= 40 slow, >= 30 sniff first), provisional (A-002).
- **A-101** Reward +1 Bond, +1 Confidence for a comfortable petting, once (the approved ceiling), provisional.
- **A-102** Esc at her question is "no answer yet": nothing recorded, she asks again next time.
- **A-103** Familiarity: enjoyed = comfortable, avoided = met, declined = no change (as Emma's DECLINED).
- **A-104** Wording, narration and emote map provisional; generic, no learned names.
- **OQ-D100** A porch waypoint for her "sitting on the porch" step (world lane, later).
- **OQ-G60** Design team: are the comfort lines and "sniff first is more forgiving" right?
- **OQ-G61** Design team: should she ask and remember the puppy's name (spec 03 §2 "can remember the puppy's name"; not built).

## 10. Out of scope

Alex, other NPCs, stat-number design beyond the approved ceiling, any change to movement or following, a petting minigame, puppy
movement (no hold, approach or retreat), `main.gd`, the encounter, world-phase routine changes, the map.
