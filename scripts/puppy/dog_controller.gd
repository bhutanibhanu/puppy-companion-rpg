## Dog controller (puppy-m1 T4-T6, design.md "Controller", "NPC-dog mode", "Hooks", "Context reactions"): the thin node that runs a PuppyBrain
## over a GridMover and a TrailFollow. It replaces the foundation's placeholder puppy and keeps
## its public API and behavior (attach / follow / color / leash / scene changes, D-024). The brain
## decides; this node only carries the decisions out (steps, facing, the hop tween, the emote).
## Script on the root Node2D of scenes/actors/dog/dog.tscn. Children (GridMover and Body are
## cross-lane contracts): GridMover, Body = 16x16 ColorRect at (-8, -8) filling the cell,
## FacingIndicator, Emote = Label above the body, hidden while no emote runs.
## Reference it as `const DogController := preload("res://scripts/puppy/dog_controller.gd")`.
##
## Follow wiring (as the placeholder):
##  - attach_to_player(router = SceneRouter): registers the dog as a persistent actor of the
##    router (it travels with the player across swaps, D-024) and, if a world is loaded, joins
##    its Actors next to the player now. After every swap (Events.scene_changed, emitted while
##    the router is still transitioning) it re-binds to the player's mover on the new grid and
##    appears on a free cell next to the player's spawn: preferring the cell behind the player,
##    never a door cell (nodes in group `doors`). A HELD puppy is placed the same way but stays
##    HELD and unbound (see Hooks). detach_from_player() undoes it.
##  - setup_follow(leader_mover, grid, cell, facing): follows any leader directly (tests, NPCs).
##  - refresh_color(db): re-reads GameState.puppy: body color from breed/fur, `dog_name` from its
##    name, and its temperament (apply_temperament). Returns the color. Call after new_game.
##    In NPC mode it reads nothing and returns the Body color unchanged.
##  - `follow` is a TrailFollow with bridge_lost_trail on (D-032), so a dog that sniffed a tile
##    off its spot walks back when the leader leaves instead of snapping. Its leash comes from
##    data/balance/puppy.json (`follow.leash_max`, provisional, A-002).
## Nothing follows until one of those is called: an unattached dog ignores scene changes, and a
## dog without a leader stands still and ticks its brain only while held or reacting.
##
## NPC-dog mode (design item 3): configure(dog_name, temperament_id, color, db) sets `npc_mode`,
## the name, the temperament (apply_temperament) and the Body color. From then on the dog never
## reads GameState: _ready skips the GameState refresh and refresh_color() returns the Body color
## unchanged. Call it before or after the node enters the tree. An NPC dog follows its owner with
## setup_follow(owner_mover, grid, cell, facing), exactly like the player's puppy.
##
## Hooks (design item 4, owner clarifications 2-3; mechanism only, when to call them is the
## encounter and npc lanes' call):
##  - hold(): brain HELD (held action "hold"), remembers the current leader, then follow.unbind():
##    the leader's swap_partner is cleared, so the leader can't swap into the dog (OQ-D10). A
##    remembered sniff rest cell is forgotten. While held, the leader walking away never moves the
##    dog and no idle action runs (only reactions show). A hold() while already held is a full
##    no-op: the held action (and so describe()) is kept and no signal fires.
##  - Only release() leaves HELD (owner clarification 2), except an explicit re-bind by code (see
##    below). In particular a router scene change keeps the attached puppy HELD: the
##    scene_changed handler moves it into the new world's Actors (as follow_player() does) and
##    sets it up on the new grid (GridMover.setup) on TrailFollow.choose_nearby(grid, player
##    cell, player facing, door cells, self), facing the player when adjacent (else the player's
##    facing). It stays HELD and unbound (the player's swap_partner stays null), with no arrival
##    reaction, and the player's mover becomes the remembered leader, so a later release()
##    re-binds to the player in the new world. `follow.excluded_cells` becomes the new world's
##    doors. No free cell: a warning, and the dog stays in Actors unplaced (no grid) until
##    release() (which re-binds and, for an unplaced dog, places it beside the leader with
##    TrailFollow.place_near_leader()) or the next scene change.
##  - approach(cell) / retreat(cell) -> bool: HELD only (else false, nothing happens) and not
##    mid-step. One deterministic step: the candidates are the WorldGrid.DIRECTIONS_4 directions
##    (in order) whose target strictly reduces (approach) / increases (retreat) the Manhattan
##    distance to `cell`; it try_steps to the first candidate not blocked for the dog
##    (grid.is_blocked(target, self)) and returns true. All candidates blocked: it turns in place
##    toward the first one and returns false. No candidate (approach while on `cell`): false.
##    Acting (step or turn) sets the brain's held action "approach" / "retreat" for describe().
##  - release() -> bool: HELD only (else false). brain.release() (-> FOLLOW), re-binds follow to
##    the remembered leader if it still exists (restores its swap_partner, resets the trail) and
##    runs follow.update() at once: a dog beyond the leash snaps next to the leader now; within
##    the leash it stays put and picks up the trail on the leader's next step (TrailFollow's
##    bridge or snap rules). Returns true.
##  - An explicit re-bind by code ends a hold first, as a release by code: setup_follow() (and so
##    follow_player() and attach_to_player() when called directly) releases the brain and forgets
##    the remembered leader before binding. The scene-change path never goes through it while
##    held (above). detach_from_player() forgets the remembered leader (a later release() then
##    only leaves HELD).
##  - react(kind) -> bool: brain.react(kind) in any state (a reaction overlay; HELD stays HELD
##    after it) and the Emote label updates at once. An unknown kind warns, returns false and
##    changes nothing.
##  - `behavior_changed(old_state, new_state)` forwards the brain's state_changed (get_state()
##    values, REACT included).
##  - describe() -> String: data.describe(brain.describe_key(), name), name = dog_name or
##    "The puppy" when empty. Matches what is visible (reaction, base state, the idle activity in
##    progress or the generic idle text once it is over, last held action); no numbers.
##
## Hold ownership (puppy-m2 T8, design.md §4.4). Every hold has one owner, `_hold_owner`: "" (not
## held by this controller's own bookkeeping), "external" (the public hold(): the encounter, npc and
## other lanes), or an INTERNAL sequence of this lane, "discovery" or "homecoming". `_seq_id` grows
## monotonically; every scheduled step or timer of an internal sequence captures it when scheduled and
## does nothing if it changed (_cancel_sequences() bumps it and clears the sequences' bookkeeping, and
## later tasks hook their state there).
##  - Internal sequences take the hold with `_hold_for(owner)` (only when the puppy is not held; it
##    runs the same internals as hold() and bumps `_seq_id`) and give it back only with
##    `_release_own(owner)` (only while that owner still owns a held puppy, else a no-op returning
##    false). They never call the public hold() / release().
##  - hold() while an internal owner holds the puppy TRANSFERS the hold: owner = "external", the
##    sequence is cancelled (`_seq_id` bumped), the brain's held action goes back to "hold", a
##    homecoming plan pose is cleared, the hold is kept and no behavior_changed fires. The sequence
##    never releases that hold. A hold() while already held externally stays a full no-op.
##  - release() additionally clears the owner, cancels any sequence and clears the plan pose.
##    _end_hold() (setup_follow / follow_player / attach_to_player), detach_from_player() and
##    leaving the tree clear the owner and cancel sequences too. When the cleared owner is INTERNAL,
##    detach_from_player() and a tree exit outside a router swap also end its hold in place
##    (_end_internal_hold_in_place: brain back to FOLLOW, remembered leader and plan pose forgotten, pose
##    re-synced; no grid, follow or placement call, so a dog that leaves the tree is never left HELD with
##    nothing able to free it); an EXTERNAL hold is left as it is (the encounter and day flow own it).
##    During a router swap the tree exit only cancels (the owner survives until scene_changed, see below).
##  - Hold lease (home-actions T2, additive; the public hold()/release() behave exactly as before).
##    `get_hold_generation()` is bumped on every hold transition (taken, released, ended in place) and on a
##    hold() that arrives while already held (a "touch"). `acquire_hold_lease(borrow_generation = -1)`
##    returns a token (> 0) or 0: with no argument the puppy must be free and the lease takes an internal
##    "action" hold it owns; with a generation it BORROWS the opener's external hold, only if the puppy is
##    held externally at exactly that generation (the borrow never releases it). A second lease is refused
##    while one is active. A lease ends, with everything it showed (leased pose, hop, bob, leash preview),
##    on any bump, a scene change, detach and tree exit; `release_hold_lease(token)` does nothing for a
##    stale token, so a late release can never touch a newer lease's pose, motion, preview or hold.
##    A lease can show: `set_action_pose(pose, token)` (a POSES id; with token 0 it is the opener's
##    unleased waiting pose, which survives leases and touches and ends with the next hold transition),
##    `play_hop(token)` / `play_bob(token, count, px)` (node-bound tweens: a paused tree freezes them) and
##    `set_leash_preview(token, on)` (the indoor LeashLine whatever `leash.attached` says; never persistent).
##  - Scene change: an EXTERNAL hold is untouched (HELD in the new world, owner stays "external").
##    An internal owner is cancelled and its hold released with _release_own first, then the puppy is
##    re-placed as an unheld follower (arrival reaction included).
##
## Behavior:
##  - `brain` (PuppyBrain) gets the temperament flavor from ContentDB through
##    apply_temperament(id, db) (also run on _ready via refresh_color()). An empty or unknown id
##    passes {} so the brain uses its fallback flavor (stay_close).
##  - `data` (BehaviorData.load_default()) holds the timings and emote text.
##  - Ticking: with `auto_tick` (default true) _process calls tick(delta). Tests set it false and
##    call tick(dt) themselves, so time is deterministic. While held, or while a reaction runs on
##    a dog that isn't on its leader's grid, tick(dt) only advances the brain (empty ctx, no
##    actions) so reactions run out. Otherwise it does nothing unless the dog stands on its
##    leader's grid (follow.is_follower_placed()). It builds the brain's ctx:
##      leader_moving = the leader's mover is mid-step;
##      settled = not leader_moving, the trail is empty, and the dog is idle or mid one of this
##        controller's own sniff steps (so a sniff never drops the brain back to FOLLOW).
##    and carries out each returned action:
##      sniff_out:  PuppyBrain.choose_sniff_cell(...) around the dog (doors = follow.excluded_cells).
##                  A cell: remember the rest cell, try_step there, sniff_result(started).
##                  NO_CELL: stationary sniff, turn in place toward DIRECTIONS_4[index % 4],
##                  sniff_result(false).
##      sniff_back: step back to the rest cell if it is adjacent and free, else stay (trail-follow
##                  picks the dog up on the leader's next step). The rest cell is forgotten.
##                  brain.end_activity("sniff") once that step finished, or at once when it
##                  can't be taken (no rest cell, not adjacent, taken, or the step is refused), so
##                  describe() stops saying the dog is sniffing once it is back (F2).
##      face_leader: turn in place toward the leader (facing_toward()), never a grid move.
##      hop:        raise Body and FacingIndicator together by one y offset tweened up to
##                  -`hop_px` and back to 0 (HOP_UP_S, HOP_DOWN_S); both are restored exactly to
##                  their rest positions (the indicator's follows the current facing, so a turn
##                  mid-hop stays correct). At the tween's end: brain.end_activity("hop"). A new
##                  hop kills a running one (both restored first). Outside the tree no tween runs:
##                  the hop ends at once. hold(), a successful react() and leaving IDLE (leader moves,
##                  scene change) stop a running hop at once (QA round 2). Leaving the tree
##                  mid-hop (_exit_tree) kills the tween,
##                  restores both and ends the hop. The root is never tweened (GridMover owns the
##                  root position).
##    Then the Emote label shows data.get_emote(brain.get_emote_kind()), visible only while a
##    kind is active. Leaving IDLE forgets a remembered rest cell and a sniff_back step under way
##    (the brain already ended the activity).
##  - Turning in place uses GridMover.place(own cell, dir): no move, no animation, only facing.
## get_state() / get_emote_text() / dog_name report what the dog is and shows.
##
## Context reactions (design item 5, T6). Presentational placeholders only (spec 01 §8: the
## personality content and when a dog reacts are the design team's to refine); both react with
## the temperament's `reaction_emote` (brain.get_reaction_emote(), fallback curious):
##  - Notice: the controller listens to Events.interaction_requested(target) while in the tree
##    (connected in _enter_tree, disconnected in _exit_tree, like scene_changed). Only the
##    player's puppy notices: an NPC dog (npc_mode) ignores it, its reactions are driven by the
##    npc / encounter lanes through react(). Also ignored while held, while the dog isn't on its
##    leader's grid (follow.is_follower_placed()), or for a null / freed target. The target's
##    cell is the first of target_cells(target) (get_cells() if it has that method, else a
##    `cells` property holding Vector2i, as a Door); no cell -> ignored. Beyond follow.leash_max
##    (Manhattan from the dog's cell) -> ignored. Otherwise the dog turns in place toward that
##    cell (facing_toward(); not while mid-step, not when it is the dog's own cell) and reacts.
##  - Arrival: after a router scene change re-places the attached puppy (follow_player()
##    succeeded in the scene_changed handler), it reacts. An unattached dog, a dog whose
##    re-placement failed, a HELD dog (placed but not re-bound, see Hooks) or an NPC dog (never
##    attached) gets no arrival reaction.
##
## Needs conditions, poses and PoseCue (puppy-m2 T6, design.md §4.2, §4.3, §4.7). The player's
## puppy only (never npc_mode, never while the encounter is active, see _new_behavior_allowed()):
##  - Conditions: every tick() reads `_puppy_state()` (the injected `state`, else GameState.puppy),
##    computes PuppyNeeds.update_levels(previous levels, stress, energy, needs) (hysteresis) and
##    passes the result to brain.set_conditions(stressed, tired). The brain's lie down delay comes
##    from `needs` once at _init (brain.set_lie_down_after). While the encounter is active (or in
##    NPC mode) the brain gets (false, false) and the stored levels are reset, so nothing carries
##    over when the encounter ends. This runs in every tick() path, held or not.
##  - Poses (published to art, docs/lanes/puppy.md): `POSES` = ["stand", "sit", "lie_down"].
##    get_pose() -> String is "lie_down" while the brain's base state is IDLE and its idle activity
##    is "lie_down" (a reaction over it still reports lie_down), else the pose of a homecoming plan
##    (`_plan_pose`, "" by default, validated against POSES; set by play_homecoming, T13), else
##    "stand". An NPC dog is always "stand". `pose_changed(pose)` fires once per real change, after
##    get_pose() already returns the new value, never for a repeat (via _sync_pose(), called at the
##    end of tick() and wherever the controller changes the brain's state). A pose changes no grid
##    cell and no GridMover state.
##  - `PoseCue`: a ColorRect child built in code in _ready (no .tscn edit), covering the lower half
##    of the body (16x8 at (-8, 0)), above Body and below FacingIndicator / Emote. Visible only
##    while get_pose() != "stand" AND `pose_cue_enabled` (exported, default true). Art sets
##    pose_cue_enabled = false (for example in Visual._ready) and it is never shown, never
##    re-shown, even on a pose change; do not set its `visible` yourself, the dog drives it. The
##    cue never touches Body's position, size or color.
##  - Walking Energy (T7, design.md §4.3): the controller listens to Events.player_moved while in the
##    tree (connected in _enter_tree, disconnected in _exit_tree). Each signal applies
##    {"energy": -cost} once through `_puppy_state().apply`, where cost =
##    PuppyNeeds.walk_cost(router.get_current_scene_id(), needs), ONLY when all hold: new behavior is
##    allowed (not an NPC dog, encounter not active), the dog is attached to a valid router, placed on
##    its leader's grid (follow.is_follower_placed()), not held, and cost > 0 (outdoors only). Else
##    nothing happens. Only Energy changes (PuppyState clamps it at its minimum). Nothing is queued: a
##    step during an encounter is never charged later.
##  - Encounter probe (T5/T7, design.md §4.1a): `_encounter_active()` asks, in order, the injected
##    `encounter_probe` (wins when valid), the director of the nearest ancestor with
##    get_encounter_director() (cached while valid), and then a bounded fallback over only the direct
##    children of the tree root: a node with get_encounter_director() (a Main that is not our
##    ancestor) is asked for its director's is_active(), and a node with both is_active() and
##    get_session() (an EncounterController) answers with its is_active(). True if any says active.
##    has_method / call only, nothing from scripts/encounter is loaded, null and freed nodes are
##    skipped, a negative answer is never cached. An NPC dog never gets this far.
##    A step that STARTED during the encounter belongs to it: the dog also listens to the player's
##    GridMover `step_started` (connected once, with an is_connected guard, when it binds to the player in
##    follow_player() and _place_held_in_world(); disconnected in detach_from_player() and _exit_tree, and
##    re-connected if the router's player changed) and samples `_encounter_active()` into the private
##    `_step_started_in_encounter` on every step start. _on_player_moved charges only when the encounter is
##    not active now AND the step did not start in it, then resets the flag, so a step that finishes
##    after the encounter's teardown (the walk-away step) is not charged, while a player_moved with no
##    fresh step_started (tests emitting it directly) behaves as before. No time-based grace.
##  - Kneel to reassure (T9, design.md §4.5, owner correction C4): the dog reads `interact` in its own
##    `_unhandled_input` (a non-echo press that nobody handled; a press the player's controller handled
##    first never reaches it). It acts only while ALL hold: input unlocked, new behavior allowed (the
##    player's puppy, no encounter), the puppy placed on its leader's grid and not held, the leader's
##    mover idle, `day1.met_puppy` true (before it the press is completely silent), and the dog within
##    needs.get_kneel("range_cells") (Manhattan) of the player. PRIORITY: if Interactable.find_at(world of
##    the player, player cell + player facing) finds anything (a prop, an NPC, an interact-trigger door)
##    the press does nothing and is NOT marked handled (the player's controller owns it). Otherwise:
##      cooldown ready: `kneel()` applies {"stress": -PuppyNeeds.kneel_relief(bond, needs)} through
##        `_puppy_state().apply` (ONLY Stress: no Bond, no other stat; Stress 0 changes nothing), turns the
##        dog to the player, react("happy"), toasts data.get_kneel_text(temperament, name) through
##        `_ui_node()`, and starts the cooldown (needs.get_kneel("cooldown_s")), even at Stress 0.
##      cooling down: no stat, no Bond, the cooldown is neither extended nor restarted, no emote; the dog
##        turns to the player and toasts data.get_kneel_cooling(...) at most once per
##        needs.get_kneel("feedback_every_s") (presses inside that window are silent).
##    The event is marked handled whenever the kneel acted (effect, feedback, or a silent press inside
##    the feedback window). `kneel() -> bool` is the public entry point with the same gates (minus the
##    event and the facing-priority check, which belong to the key press): true only when a relief was
##    applied. `get_kneel_cooldown() -> float` is the seconds left (0 when ready). Both timers
##    (`_kneel_cd`, `_kneel_feedback_cd`) are advanced only by tick(dt), on every tick path. A successful
##    kneel does not touch the feedback timer. The toast text never shows a number.
##  - `LeashLine` (puppy-m2 T15, design.md §4.9, scripts/puppy/leash_line.gd): a code-built Node2D child
##    named "LeashLine", built in _ready for the player's puppy only (an NPC dog has none; configure() on
##    a dog that already built one removes it). It draws a thin dark line from the body centre to the
##    player's actor each frame and is a pure view: no collision, no grid presence, no step, no facing,
##    Body, PoseCue, trail or stat change. FOLLOWING IS UNCHANGED (trail_follow.gd is untouched).
##    `is_leash_line_visible()` is true only when ALL hold: Leash.is_attached(leash_state), the dog is
##    not an NPC dog, it is placed on a grid, the router's current scene id is in
##    needs.get_outdoor_scenes() (no router: hidden), `leash_line_enabled`, and a player endpoint exists.
##    `leash_line_enabled` (exported, default true) is art's switch like pose_cue_enabled: while false
##    the line is never shown and never re-shown (do not set the node's `visible` yourself).
##    `leash_state` (default null = the GameState autoload) is the object Leash.is_attached reads, so
##    tests need no autoload.
##    ENDPOINT (stable while HELD): `get_leash_anchor() -> Node2D` is the player's actor, never taken from
##    follow.get_leader() first (it is null while the puppy is held, so an encounter's staging or any hold
##    keeps the line). Order: the router's get_player(), then the actor of the remembered `_held_leader`,
##    then the actor of follow.get_leader(); null when none is in the tree. Held or not, an attached
##    outdoor placed puppy shows the line, also after a scene-change placement.
##  - Discovery watch reaction (T10, design.md §4.4, the contract agreed with world-m2): the ONLY trigger is the
##    same `Events.interaction_requested(target)` listener as the notice reaction. There is no public
##    react_to_discovery and no new Events signal. A target is a discovery when it is a valid node in the
##    group `discovery` (DISCOVERY_GROUP). Such a target gets exactly ONE reaction path: the private
##    `_react_to_discovery(target) -> bool`, never also the generic notice reaction, whether that returns
##    true or false. A discovery with an empty `interaction_id` or no first cell (target_cells()) is
##    ignored with a push_warning (no notice either). An NPC dog ignores every discovery. Non-discovery
##    targets run the notice path exactly as before.
##    `_react_to_discovery` acts only when `_new_behavior_allowed()`, the dog is placed on its leader's
##    grid and not held, no discovery sequence runs (`_discovery_busy`), and
##    the first cell is within follow.leash_max (Manhattan). Otherwise it returns false and changes nothing
##    (no emote, no turn). When it acts it reads PuppyNeeds.discovery_plan(Confidence, brain.is_stressed(),
##    the puppy's temperament, needs), turns toward the first cell (no-op mid-step), shows the plan's
##    `watch_emote` with react() (curious "curious", playful "excited", cautious "uneasy") and, for a
##    plan.hop (playful), starts the visual hop AFTER react() (react() stops a running hop; that hop is
##    exempt from tick()'s "no hop outside IDLE" rule, `_reaction_hop`). It returns true. Repeat reactions
##    are allowed (each E may react again). This watch reaction moves nothing, holds nothing and writes no
##    stat or flag. When plan.go is true it then calls `_start_investigation(target, plan)` (T11, below).
##  - Investigation sequence (T11, design.md §4.4, owner corrections C2 and C3). A TICK-DRIVEN state machine:
##    no await, no tween, no Timer node. Everything advances in tick(dt) (before _tick_brain, on every tick)
##    and in the dog mover's step_finished, so nothing can outlive the node and tests are deterministic.
##    OWNERSHIP: it takes the hold with `_hold_for("discovery")` (nothing happens if the puppy is already
##    held, by anyone) and gives it back only through `_release_own("discovery")`. The private record (target
##    id, discovery cell, rest cell = the dog's cell when it started, captured `_seq_id`, phase, phase timer,
##    elapsed, the go emote, reward done) is "live" only while `_discovery_busy`, the captured `_seq_id` is the
##    current one, the brain is held and `_hold_owner` is "discovery". `_cancel_sequences()` clears it.
##    PHASES: DELAY (waits plan.watch_s, the watch reaction already showed; a mid-step dog finishes its step
##    first) -> STEP_OUT (ONE step, `PuppyBrain.choose_investigate_cell`: a cell the idle sniff may use, within
##    2 of the player, that strictly reduces the distance to the discovery; held action "approach"; no cell or a
##    refused step ENDS the attempt as BLOCKED) -> SNIFF (on the step's step_finished, behavior.json
##    timing.sniff_s, shows the plan's go emote) -> at its END, in ONE synchronous block and only while live:
##    if `puppy.discovered.<interaction_id>` is not already true, write that flag and apply
##    {"confidence": +discovery.confidence_gain} through `_puppy_state().apply` (the flag and that stat, once,
##    nothing else). This is the ONLY place the flag is written; a repeat of a flagged id runs everything
##    except the reward. -> STEP_BACK (held action "retreat", back to the rest cell if it is adjacent and free,
##    else skipped) -> `_release_own("discovery")`.
##    INTERRUPTIONS, each ends the sequence with NO reward unless the reward block already ran (a cancel
##    after it keeps the reward) and never releases a hold this lane does not own:
##      foreign hold(): ownership moves to "external", the sequence is cleared, the hold is KEPT;
##      foreign release(): released as asked, sequence cleared;
##      setup_follow / follow_player / attach / detach, leaving the tree: sequence cleared (_end_hold etc.);
##      scene change: the internal hold is released first (T8), nothing stays HELD into the next world;
##      the encounter becoming active (checked each tick) or the player leaving the leash / the leader freed
##        (Manhattan from the dog to `_held_leader` > follow.leash_max): `_release_own`, no shrug;
##      failed movement (no cell, a refused step, a step that never finishes: elapsed > discovery.max_total_s):
##        BLOCKED = `_release_own`, a short `curious` shrug, no flag, no stat, `_discovery_busy` false so the
##        player can try again. Past the reward, a timeout just ends quietly (the reward stands).
##    SNIFF IN PLACE: when STEP_OUT would start and the dog is already adjacent to the discovery cell
##    (Manhattan <= 1), it does not step and it is NOT blocked: it turns toward the discovery and sniffs where
##    it stands (same sniff_s, same reward block at the end of the sniff, same interruptions). Its rest cell is
##    its own cell, so there is no STEP_BACK and `_release_own("discovery")` follows the reward directly. A dog
##    that is NOT adjacent and has no strictly closer allowed cell (wall, boxed in) still ends BLOCKED.
##    A second E while busy is ignored (_react_to_discovery). A playful puppy's `!` hop is restarted after the
##    hold (taking the hold stops a hop); an external hold() stops it.
##  - Recognition emote (T12, design.md §4.6, owner-approved scope: ONLY an emote for familiar people and dogs,
##    comfortable -> happy, met -> curious, otherwise nothing, via PuppyNeeds.recognition). NO hesitation, no
##    avoidance, no stat change, no memory write (GameState.to_dict() is identical before and after). A
##    countdown `_recog_cd` advances in tick(dt) beside the other timers (every tick path; `_clock` is the tick
##    time). When it runs out it restarts at needs.get_recognition("scan_every_s") and a scan runs ONLY while
##    ALL hold: new behavior allowed (not an NPC dog, encounter not active), attached to a valid router, placed
##    on the leader's grid, not held, no discovery sequence, AND the recognition is SUBORDINATE to every other
##    cue: not stressed, not tired, pose "stand", the brain not in REACT (notice, discovery watch, kneel happy,
##    arrival) and no idle emote showing. If any is false nothing is scanned and NOTHING is marked recognized,
##    so the emote can still show once the dog is calm.
##    The scan looks at the siblings under the dog's parent (the world's Actors): NPC people (nodes with
##    get_npc_id() and get_mover(); subject = the NPC id) and NPC dogs (DogControllers in npc_mode; subject =
##    recognition_subject(dog_name), the snake_cased name such as "cooper", skipped when not a valid id), within
##    needs.get_recognition("radius_cells") (Manhattan, mover cells). A subject's level is the highest
##    NpcMemory.get_familiarity(record, subject) over every String key of GameState.npcs (unfamiliar < met <
##    comfortable). At most ONE subject per scan: the nearest one that is armed and whose emote is non-empty
##    (ties: higher level, then subject id); the dog react()s it and marks it recognized at `_clock`. Once per
##    sighting: a recognized subject re-arms only after a scan saw it OUT of range (or gone) AND
##    needs.get_recognition("rearm_s") of tick time passed since it was recognized.
##  - Homecoming (T13, design.md §4.7, owner decision 3): `play_homecoming() -> String`, called by day-flow. Returns ""
##    and changes nothing for an NPC dog, an encounter that is active (_new_behavior_allowed()), a dog that is not on
##    a grid (unplaced), or a hold someone else owns (a push_warning); a SECOND call while this method's own plan is
##    still running or posed is idempotent: it changes nothing and returns the same pose id again. Otherwise it reads
##    PuppyNeeds.homecoming(stress, energy, temperament, needs) from `_puppy_state()` (no hysteresis, nothing is
##    written to any stat), takes the hold as owner "homecoming" (no swap, no autonomous action) and returns the plan's
##    pose ("lie_down" / "sit") AT ONCE, while the walk is still to come.
##    PLACE: "player" = stay when already within Manhattan 1 of the remembered leader (`_held_leader`), else the
##    nearest free cell beside it (DogPath.shortest_path, goals in DIRECTIONS_4 order); "bed" = the free walkable cell
##    beside the world's `object:bed` marker (the first cell of get_marker_cells; the world is Interactable.world_of(self),
##    else the router's get_world()): candidates are the four neighbours of the bed cell that are in bounds, not solid,
##    not door cells (follow.excluded_cells and the world's `doors`) and not the leader's cell, chosen by the shortest
##    path, ties in DIRECTIONS_4 order. The bed tile itself is NEVER entered (it is also avoided as a path cell), no
##    occupancy rule is bent, and the path may be at most needs.get_homecoming("max_steps") steps. No marker, no free
##    neighbour, no path or too far: it falls back to beside the player (and still returns the pose).
##    WALK: tick-driven like the discovery sequence (no await, no tween, no Timer): in tick(dt), whenever the dog's
##    mover is free, ONE try_step along the stored path (held action "approach"). A refused step, or the time passing
##    the safety cap (max(path steps, max_steps) * 3 * the mover's step_time + 2 s), ends the walk and poses the dog
##    WHERE IT STANDS. If the encounter becomes active mid-walk this lane releases its own hold (like the discovery).
##    ARRIVAL (or no walk needed): `_plan_pose` = the plan pose (so get_pose() and pose_changed follow), the held
##    action goes back to "hold", the dog turns toward the bed when resting at the bed, and react(plan.emote) shows
##    the emote ("sleepy" / "curious" / "happy"; none for the stress row). The hold stays until release().
##    `get_rest_toward() -> Vector2i`: the unit direction from the dog's cell to the bed cell once it has ARRIVED at the
##    bed resting cell, else Vector2i.ZERO (beside the player, still walking, a walk that ended early, or not posed).
##    describe(): while a plan pose is set and no reaction runs it says data.describe("pose_" + pose).
##    Interruptions: a foreign hold() (the hold is kept, the plan and its pose cleared), a foreign release(), setup_follow,
##    attach / detach, leaving the tree and a scene change all clear the record through _cancel_sequences() and nothing
##    continues. release() (T8) clears the owner and the pose and stands the dog up (pose_changed("stand")).
extends Node2D

const Self := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")
const PuppyNeeds := preload("res://scripts/puppy/puppy_needs.gd")
const DogPath := preload("res://scripts/puppy/dog_path.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const LeashLine := preload("res://scripts/puppy/leash_line.gd")

const BALANCE_PATH: String = "res://data/balance/puppy.json"
const DOOR_GROUP: StringName = &"doors"
## The group world-m2 puts a discovery Interactable in (see the header).
const DISCOVERY_GROUP: StringName = &"discovery"
## The world marker of the pet bed (data/maps/house.json): the homecoming's bed place.
const BED_MARKER: String = "object:bed"
## Body color while no valid fur is selected (before new_game). A placeholder, not a fur.
const PLACEHOLDER_COLOR: Color = Color(0.6, 0.6, 0.6, 1.0)
## Facing indicator center offset from the body center, toward the facing side.
const INDICATOR_OFFSET: float = 5.0
## Seconds of the hop's way up and way down (presentational).
const HOP_UP_S: float = 0.1
const HOP_DOWN_S: float = 0.1
## Seconds of one half of a leased bob (down or back up).
const BOB_HALF_S: float = 0.15
const NO_CELL: Vector2i = WorldGrid.NO_CELL
## describe() name when the dog has none.
const FALLBACK_NAME: String = "The puppy"
## The pose ids published to art (see the header).
const POSES: Array[String] = ["stand", "sit", "lie_down"]
const POSE_STAND: String = "stand"
const POSE_LIE_DOWN: String = "lie_down"
## Familiarity levels, lowest first (NpcMemory's vocabulary), for the recognition scan (T12).
const RECOGNITION_LEVELS: Array[String] = ["unfamiliar", "met", "comfortable"]
## The flag that opens the kneel (set by the opening flow's first meeting, A-011).
const MET_PUPPY_FLAG: String = "day1.met_puppy"
## Hold owners (see the header). The internal ones belong to this lane's sequences.
const OWNER_EXTERNAL: String = "external"
const OWNER_DISCOVERY: String = "discovery"
const OWNER_HOMECOMING: String = "homecoming"
## home-actions (hold lease, see the header): the hold an action lease takes on an unheld puppy.
const OWNER_ACTION: String = "action"
const INTERNAL_OWNERS: Array[String] = [OWNER_DISCOVERY, OWNER_HOMECOMING, OWNER_ACTION]
## The investigation's phases (see the header).
enum DiscoveryPhase { NONE, DELAY, STEP_OUT, SNIFF, STEP_BACK }
## The flag the once-only reward writes: puppy.discovered.<interaction_id>.
const DISCOVERED_FLAG_PREFIX: String = "puppy.discovered."
## Float slack for the phase timers.
const EPSILON: float = 0.000001
## The PoseCue bar: the lower half of the 16x16 Body cell, a flat dark graybox cue.
const POSE_CUE_NAME: String = "PoseCue"
const POSE_CUE_POSITION: Vector2 = Vector2(-8, 0)
const POSE_CUE_SIZE: Vector2 = Vector2(16, 8)
const POSE_CUE_COLOR: Color = Color(0.1, 0.07, 0.05, 0.55)

## Forwards brain.state_changed: get_state() went from `old_state` to `new_state`.
signal behavior_changed(old_state: int, new_state: int)
## get_pose() went to `pose` (a POSES id). Once per real change, after get_pose() returns it.
signal pose_changed(pose: String)

## When true, _process ticks the brain with the frame delta. Tests turn it off and call tick().
@export var auto_tick: bool = true
## While false, PoseCue is never shown and never re-shown (art's switch, see the header).
@export var pose_cue_enabled: bool = true:
	set(value):
		pose_cue_enabled = value
		_refresh_pose_cue()
## While false, the outdoor LeashLine is never shown and never re-shown (art's switch, see the header).
@export var leash_line_enabled: bool = true:
	set(value):
		leash_line_enabled = value
		refresh_leash_line()

## The trail-follow logic (leader = the player's mover once attached).
var follow: TrailFollow = TrailFollow.new()
## Presentational timings and emote text.
var data: BehaviorData = BehaviorData.load_default()
## Needs rules data (thresholds, lie down delay). Loaded once per dog; caching it across dogs is a
## deferred follow-up, like BehaviorData above.
var needs: NeedsData = NeedsData.load_default()
## The behavior FSM.
var brain: PuppyBrain = PuppyBrain.new()
## The dog's name (GameState.puppy.name via refresh_color(), or configure() in NPC mode).
var dog_name: String = ""
## True once configure() made this an NPC dog: it never reads GameState. Set only by configure().
var npc_mode: bool = false
## Injectables (see the header): null / empty means "use the autoload or build the default".
var ui: Node = null
var state: PuppyState = null
var memory: NpcMemory = null
var encounter_probe: Callable = Callable()
## The object Leash.is_attached reads (a GameState-shaped fake in tests). null = the GameState autoload.
var leash_state: Object = null

var _router: Node = null  # set by attach_to_player()
var _rest_cell: Vector2i = NO_CELL  # where a sniff started, until its sniff_back
var _starting_own_step: bool = false  # true while this node calls try_step for a sniff
var _own_step: bool = false  # the dog's current step is one of this node's sniff steps
var _body_rest: Vector2 = Vector2(-8, -8)
var _hop_tween: Tween = null
var _hop_offset: float = 0.0  # current hop y offset of Body and FacingIndicator (<= 0, 0 at rest)
var _sniff_back_step: bool = false  # the dog's sniff_back step is under way (end_activity on finish)
var _held_leader: GridMover = null  # the leader when hold() unbound follow, for release()
var _encounter_host: Node = null  # the cached ancestor with get_encounter_director() (see the header)
var _levels: Dictionary = {"stressed": false, "tired": false}  # the last PuppyNeeds levels
var _plan_pose: String = ""  # the pose of a homecoming plan ("" = none, T13 sets it)
var _last_pose: String = POSE_STAND  # what pose_changed last reported
var _pose_cue: ColorRect = null
var _leash_line: Node2D = null
var _step_source: Object = null  # the player's GridMover whose step_started we listen to (T7)
var _step_started_in_encounter: bool = false  # the player's last step started during the encounter
var _hold_owner: String = ""  # who owns the current hold (see the header)
var _seq_id: int = 0  # bumped whenever an internal sequence starts or is cancelled (see the header)
var _kneel_cd: float = 0.0  # seconds left on the kneel cooldown (T9)
var _kneel_feedback_cd: float = 0.0  # seconds before the next cooling feedback line may show (T9)
var _discovery_busy: bool = false  # a discovery sequence runs (see the header; cleared by _cancel_sequences)
var _disc_id: String = ""  # the live investigation's discovery interaction_id
var _disc_cell: Vector2i = NO_CELL  # the discovery's first cell
var _disc_rest: Vector2i = NO_CELL  # the dog's cell when the investigation started
var _disc_seq: int = -1  # the `_seq_id` the investigation captured
var _disc_phase: int = DiscoveryPhase.NONE
var _disc_timer: float = 0.0  # seconds left in a DELAY or SNIFF phase
var _disc_elapsed: float = 0.0  # seconds since the investigation started
var _disc_go_emote: String = ""
var _disc_step_pending: bool = false  # the dog's own investigation step is under way
var _disc_rewarded: bool = false  # the reward block already ran
var _clock: float = 0.0  # tick time accumulated by tick() (T12)
var _recog_cd: float = 0.0  # seconds until the next recognition scan (T12)
var _recog: Dictionary = {}  # subject -> {at: float (_clock when recognized), out: bool (seen out of range since)}
var _reaction_hop: bool = false  # the running hop is a discovery reaction (exempt from tick()'s IDLE-only stop)
var _home_busy: bool = false  # the homecoming walk runs (cleared by _cancel_sequences)
var _home_seq: int = -1  # the `_seq_id` the homecoming plan captured
var _home_pose: String = ""  # the live plan's pose ("" = no plan), kept while the pose is held
var _home_emote: String = ""  # the live plan's emote ("" = none)
var _home_path: Array[Vector2i] = []  # the cells still to step to
var _home_bed: Vector2i = NO_CELL  # the bed cell when the walk goes to the bed's resting cell
var _home_rest_bed: Vector2i = NO_CELL  # the bed cell once ARRIVED at the bed resting cell (get_rest_toward)
var _home_elapsed: float = 0.0  # seconds of the walk so far
var _home_cap: float = 0.0  # the walk's safety cap in seconds
var _hold_gen: int = 0  # bumped on every hold transition and on a hold() that arrives while held (see the header, "Hold lease")
var _lease_next: int = 0  # the last lease token handed out
var _lease_token: int = 0  # the current lease (0 = none)
var _lease_borrowed: bool = false  # the current lease owns no hold (it borrows the opener's)
var _lease_gen: int = 0  # the `_hold_gen` the current lease captured
var _lease_motion: bool = false  # the running hop or bob was played under the current lease
var _action_pose: String = ""  # an action pose ("" = none, see set_action_pose)
var _pose_leased: bool = false  # the action pose was set under a lease (cleared with it)
var _preview_on: bool = false  # the lease-owned indoor leash preview
var _motion_tween: Tween = null  # the leased hop or bob


func _init() -> void:
	follow.leash_max = read_leash_max(BALANCE_PATH)
	follow.bridge_lost_trail = true
	brain.configure({}, data)
	brain.set_lie_down_after(needs.get_energy("lie_down_after_s"))
	brain.state_changed.connect(_on_brain_state_changed)


func _ready() -> void:
	_body_rest = get_body().position
	var mover: GridMover = get_mover()
	mover.facing_changed.connect(_update_indicator)
	mover.step_started.connect(_on_dog_step_started)
	mover.step_finished.connect(_on_dog_step_finished)
	_update_indicator(mover.facing)
	_build_pose_cue()
	_build_leash_line()
	if not npc_mode:
		refresh_color()
	_sync_emote()
	_sync_pose()


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)
	if not Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.connect(_on_interaction_requested)
	if not Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.connect(_on_player_moved)


func _exit_tree() -> void:
	# Leaving during a swap is normal: the binding stays, scene_changed re-places the dog.
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	if Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.disconnect(_on_interaction_requested)
	if Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.disconnect(_on_player_moved)
	_unwatch_player_steps()
	_clear_lease()  # a lease never survives leaving the tree (home-actions)
	if is_instance_valid(_router) and _router.call("is_transitioning"):
		_cancel_sequences()  # a swap: scene_changed settles the owner (see the header)
	else:
		_end_internal_hold_in_place()  # no grid or follow calls: the mover may have left its grid
	_stop_hop()  # a bound tween can't finish outside the tree: never leave Body/indicator raised


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		follow.unbind()
		if is_instance_valid(_router):
			_router.call("remove_persistent_actor", self)


func _process(delta: float) -> void:
	if auto_tick:
		tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _on_interact_event(event):
		get_viewport().set_input_as_handled()


func get_mover() -> GridMover:
	return get_node("GridMover") as GridMover


func get_body() -> ColorRect:
	return get_node("Body") as ColorRect


## The brain's visible state (a PuppyBrain.State value).
func get_state() -> int:
	return brain.get_state()


## The emote text shown right now, "" while the Emote label is hidden.
func get_emote_text() -> String:
	var label: Label = get_node("Emote") as Label
	return label.text if label.visible else ""


## `follow.leash_max` from the balance file at `path`, or TrailFollow.DEFAULT_LEASH_MAX with a
## warning if it is missing or not a whole number >= 1.
static func read_leash_max(path: String) -> int:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var section: Variant = parsed.get("follow") if parsed is Dictionary else null
	var value: Variant = section.get("leash_max") if section is Dictionary else null
	if (value is int or value is float) and value >= 1 and float(value) == floorf(value):
		return int(value)
	push_warning("DogController: no valid follow.leash_max in %s, using %d" % [path, TrailFollow.DEFAULT_LEASH_MAX])
	return TrailFollow.DEFAULT_LEASH_MAX


## The body color for a fur: its ContentDB color, or PLACEHOLDER_COLOR when the ids are empty
## (before new_game, no warning) or the fur is unknown (ContentDB warns).
static func fur_color(db: ContentDB, breed_id: String, fur_id: String) -> Color:
	if db == null or breed_id.is_empty() or fur_id.is_empty():
		return PLACEHOLDER_COLOR
	var hex: String = str(db.get_fur(breed_id, fur_id).get("color", ""))
	return Color.html(hex) if Color.html_is_valid(hex) else PLACEHOLDER_COLOR


## The unit direction to face from `from` toward `to`: the step direction when adjacent, else
## the dominant axis (ties: horizontal). Vector2i.ZERO when the cells are equal.
static func facing_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var d: Vector2i = to - from
	if d == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


## Re-reads GameState.puppy: colors the body from its breed/fur (ContentDB.load_default() unless
## `db` is given), sets `dog_name`, applies its temperament, and returns the color. Call after
## GameState.new_game sets the puppy. In NPC mode: reads nothing, returns the Body color.
func refresh_color(db: ContentDB = null) -> Color:
	if npc_mode:
		return get_body().color
	var breed_id: String = GameState.puppy.breed_id
	var fur_id: String = GameState.puppy.fur_id
	var temperament_id: String = GameState.puppy.temperament_id
	if db == null and ((not breed_id.is_empty() and not fur_id.is_empty()) or not temperament_id.is_empty()):
		db = ContentDB.load_default()
	var color: Color = fur_color(db, breed_id, fur_id)
	get_body().color = color
	dog_name = GameState.puppy.name
	apply_temperament(temperament_id, db)
	return color


## Gives the brain the flavor of `temperament_id` from ContentDB (load_default() unless `db` is
## given). An empty id uses {} silently; an unknown id uses {} (ContentDB warns). With {} the
## brain falls back to its default flavor. The brain keeps its current state.
func apply_temperament(temperament_id: String, db: ContentDB = null) -> void:
	var flavor: Dictionary = {}
	if not temperament_id.is_empty():
		if db == null:
			db = ContentDB.load_default()
		var record: Dictionary = db.get_temperament(temperament_id)
		var raw: Variant = record.get("flavor", {})
		if raw is Dictionary:
			flavor = raw
	brain.configure(flavor, data)


## Makes this an NPC dog (see the header): `npc_mode` on, name, temperament (ContentDB
## load_default() unless `db` is given) and Body color. Never touches GameState.
func configure(name_text: String, temperament_id: String, color: Color, db: ContentDB = null) -> void:
	npc_mode = true
	_remove_leash_line()
	dog_name = name_text
	apply_temperament(temperament_id, db)
	get_body().color = color


## Follows `leader_mover`. With a `grid`, the dog is set up on it at `cell` facing `facing`;
## without one it is placed next to the leader on the leader's grid (follow.place_near_leader()).
## Returns false (with a warning) if the leader is null or the placement fails.
func setup_follow(leader_mover: GridMover, grid: WorldGrid = null, cell: Vector2i = WorldGrid.NO_CELL,
		facing: Vector2i = Vector2i.DOWN) -> bool:
	if leader_mover == null:
		push_warning("DogController.setup_follow: no leader")
		return false
	_end_hold()
	if not follow.bind(leader_mover, get_mover()):
		return false
	_rest_cell = NO_CELL
	_sniff_back_step = false
	if grid == null:
		return follow.place_near_leader()
	var placed: bool = get_mover().setup(grid, cell, facing)
	follow.reset()
	return placed


## Makes the dog the player's follower through `router` (the SceneRouter autoload by default):
## registers it as a persistent actor and, if a world is loaded, follows the player there now.
## Returns true if it is now following in a world (false before the first go_to: it then joins
## on the first swap).
func attach_to_player(router: Node = null) -> bool:
	_router = router if router != null else SceneRouter
	_router.call("add_persistent_actor", self)
	return follow_player()


## Stops travelling with the player and following it. The dog stays where it is.
func detach_from_player() -> void:
	if is_instance_valid(_router):
		_router.call("remove_persistent_actor", self)
	_router = null
	_clear_lease()
	_end_internal_hold_in_place()  # an internal hold ends here (the dog stays where it is); an external one stays
	_held_leader = null
	_unwatch_player_steps()
	follow.unbind()


## Moves the dog into the current world's Actors (if it isn't there), re-binds it to the
## router's player and places it next to the player, skipping door cells. Returns false if not
## attached, no world is loaded, or no cell is free.
func follow_player() -> bool:
	if not is_instance_valid(_router):
		return false
	var world: Node = _router.call("get_world")
	if world == null:
		return false
	_join_actors(world)
	var player: Node = _router.call("get_player")
	follow.excluded_cells = door_cells(world)
	var leader: GridMover = player.call("get_mover") as GridMover
	_watch_player_steps(leader)
	return setup_follow(leader)


## The scene-change placement of a HELD attached puppy (see the header): into the world's Actors,
## set up next to the player on its grid, still HELD and unbound, the player's mover remembered
## for release(). Returns false (warning when no cell is free) if it couldn't be placed.
func _place_held_in_world() -> bool:
	var world: Node = _router.call("get_world")
	if world == null:
		return false
	_join_actors(world)
	var leader: GridMover = _router.call("get_player").call("get_mover") as GridMover
	_held_leader = leader
	_watch_player_steps(leader)
	_rest_cell = NO_CELL
	_sniff_back_step = false
	follow.excluded_cells = door_cells(world)
	var grid: WorldGrid = leader.get_grid() if leader != null else null
	if grid == null:
		push_warning("DogController: the player has no grid; the held dog stays unplaced")
		return false
	var cell: Vector2i = TrailFollow.choose_nearby(grid, leader.cell, leader.facing, follow.excluded_cells, self)
	if cell == NO_CELL:
		push_warning("DogController: no free cell near the player at %s; the held dog stays unplaced" % [leader.cell])
		return false
	var facing: Vector2i = facing_toward(cell, leader.cell) if TrailFollow.is_adjacent(cell, leader.cell) \
			else leader.facing
	if not GridMover.is_direction(facing):
		facing = Vector2i.DOWN
	return get_mover().setup(grid, cell, facing)


## Moves the dog under `world`'s Actors if it isn't there yet.
func _join_actors(world: Node) -> void:
	var actors: Node = world.get_node("Actors")
	if get_parent() != actors:
		if get_parent() != null:
			get_parent().remove_child(self)
		actors.add_child(self)


## The cells of every door (group `doors`) under `world`.
static func door_cells(world: Node) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not world.is_inside_tree():
		return out
	for door: Node in world.get_tree().get_nodes_in_group(DOOR_GROUP):
		if world.is_ancestor_of(door):
			out.append_array(door.get("cells"))
	return out


## The cells of an interaction target: target.get_cells() if it has that method, else its
## `cells` property (a Door). Only Vector2i entries are kept; [] when it has neither.
static func target_cells(target: Node) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if target == null:
		return out
	var raw: Variant = target.call("get_cells") if target.has_method("get_cells") else target.get("cells")
	if raw is Array:
		for c: Variant in raw:
			if c is Vector2i:
				out.append(c)
	return out


## Advances the brain by `dt` seconds and carries out its actions (see the header). Does nothing
## unless the dog stands on its leader's grid.
func tick(dt: float) -> void:
	_kneel_cd = maxf(0.0, _kneel_cd - dt)
	_kneel_feedback_cd = maxf(0.0, _kneel_feedback_cd - dt)
	_clock += dt
	_recog_cd -= dt
	_tick_discovery(dt)
	_tick_homecoming(dt)
	_update_conditions()
	_tick_brain(dt)
	_tick_recognition()
	_sync_pose()


## The body of tick(): the held / react path and the normal path (see the header).
func _tick_brain(dt: float) -> void:
	if brain.is_held() or (brain.get_state() == PuppyBrain.State.REACT and not follow.is_follower_placed()):
		brain.tick(dt, {})  # HELD ignores ctx; an unplaced dog only runs out its reaction
		_sync_emote()
		return
	if not follow.is_follower_placed():
		return
	var mover: GridMover = get_mover()
	var leader: GridMover = follow.get_leader()
	var leader_moving: bool = leader.is_moving()
	var settled: bool = not leader_moving and follow.get_trail().is_empty() \
			and (not mover.is_moving() or _own_step)
	var actions: Array[Dictionary] = brain.tick(dt, {"leader_moving": leader_moving, "settled": settled})
	for action: Dictionary in actions:
		match str(action.get("type", "")):
			"sniff_out":
				_sniff_out(int(action.get("index", 0)))
			"sniff_back":
				_sniff_back()
			"face_leader":
				_turn(facing_toward(mover.cell, leader.cell))
			"hop":
				_hop()
	if brain.get_base_state() != PuppyBrain.State.IDLE:
		_rest_cell = NO_CELL
		_sniff_back_step = false
		if not _reaction_hop:
			_stop_hop()  # leaving IDLE ends a hop at once: no autonomous motion outside IDLE
	_sync_emote()


# --- Hooks (see the header) ----------------------------------------------------------------------

## Enters HELD and unbinds follow (no swap with the leader). A no-op when already held.
func hold() -> void:
	if brain.is_held():
		_bump_hold()  # a hold() that arrives while already held is a detectable touch: any lease is invalid now (behaviour unchanged)
		if _hold_owner in INTERNAL_OWNERS:
			_hold_owner = OWNER_EXTERNAL  # transfer: the sequence ends, the hold stays (see the header)
			_cancel_sequences()
			brain.set_held_action("hold")
			_plan_pose = ""
			_stop_hop()  # a held puppy never hops on its own (the playful watch hop ends)
			_sync_pose()
		return  # otherwise keeps the held action, the remembered leader and the signal quiet
	_take_hold()
	_hold_owner = OWNER_EXTERNAL


func is_held() -> bool:
	return brain.is_held()


## One step toward `cell` while held (see the header). True if a step started.
func approach(cell: Vector2i) -> bool:
	return _held_step(cell, true)


## One step away from `cell` while held (see the header). True if a step started.
func retreat(cell: Vector2i) -> bool:
	return _held_step(cell, false)


## Leaves HELD, re-binds follow to the remembered leader and re-evaluates at once (see the
## header). False (nothing changes) when not held.
func release() -> bool:
	if not brain.is_held():
		return false
	_clear_hold_owner()
	_plan_pose = ""
	_release_hold()
	return true


## The internals of hold() for a free puppy: unbind follow, brain HELD, hop stopped. The owner is
## the caller's to set.
func _take_hold() -> void:
	_bump_hold()
	_action_pose = ""
	_held_leader = follow.get_leader()
	follow.unbind()
	_rest_cell = NO_CELL
	_sniff_back_step = false
	_stop_hop()  # HELD beats idle: a hop in progress ends now (owner clarification 2)
	brain.hold()
	_sync_emote()
	_sync_pose()


## The internals of release() for a held puppy (the caller checked it is held and settled the owner).
func _release_hold() -> void:
	var leader: GridMover = _held_leader
	_held_leader = null
	_bump_hold()
	_action_pose = ""
	brain.release()
	if is_instance_valid(leader) and follow.bind(leader, get_mover()):
		if not follow.is_follower_placed():
			follow.place_near_leader()  # e.g. a held scene change found no free cell
		follow.update()
	_sync_emote()
	_sync_pose()


## An internal sequence takes the hold for `owner` (see the header). False, nothing changed, when
## the puppy is already held (by anyone) or `owner` is not an internal owner. A true result starts a
## new sequence: `_seq_id` was bumped, so capture it after this call.
func _hold_for(owner: String) -> bool:
	if brain.is_held() or not owner in INTERNAL_OWNERS:
		return false
	_cancel_sequences()
	_take_hold()
	_hold_owner = owner
	return true


## An internal sequence gives its hold back (see the header). A no-op returning false unless
## `owner` still owns a held puppy. It also ends the sequence (`_seq_id` bumped).
func _release_own(owner: String) -> bool:
	if _hold_owner != owner or not brain.is_held():
		return false
	_hold_owner = ""
	_cancel_sequences()
	_plan_pose = ""
	_release_hold()
	return true


## Ends every internal sequence: every step or timer that captured the old `_seq_id` does nothing
## from now on, and the discovery investigation's record is cleared. Later tasks clear their own
## sequence state here.
func _cancel_sequences() -> void:
	_seq_id += 1
	_clear_discovery()
	_clear_homecoming()


## Forgets the hold's owner and cancels sequences (the hold itself is the caller's business).
func _clear_hold_owner() -> void:
	_hold_owner = ""
	_cancel_sequences()


## Clears the owner and cancels sequences like _clear_hold_owner(), and when the owner was INTERNAL also
## ends its hold in place: the brain goes back to FOLLOW, the remembered leader and the plan pose are
## forgotten, pose and emote re-sync. No grid, follow or placement call (the dog may be leaving the tree,
## or is about to be unbound). An EXTERNAL hold, or no owner, is left exactly as it is.
func _end_internal_hold_in_place() -> void:
	var owner: String = _hold_owner
	_clear_hold_owner()
	if not owner in INTERNAL_OWNERS or not brain.is_held():
		return
	_held_leader = null
	_plan_pose = ""
	_bump_hold()
	_action_pose = ""
	brain.release()
	_sync_emote()
	_sync_pose()


# --- Hold lease (home-actions, see the header) ----------------------------------------------------

## The hold generation: bumped on every hold transition (taken, released, ended in place) and on a
## hold() that arrives while already held. A caller that recorded it after its own hold can tell later
## that someone else touched the hold.
func get_hold_generation() -> int:
	return _hold_gen


## A hold transition or touch: the generation moves and any lease ends (its visuals are cleared; the
## hold itself is the caller's business).
func _bump_hold() -> void:
	_hold_gen += 1
	_clear_lease()


## Takes a lease for an action sequence and returns its token (> 0), or 0 with nothing changed.
## `borrow_generation` < 0: the puppy must be free, the lease takes an `action` hold and owns it.
## `borrow_generation` >= 0: the puppy must be held EXTERNALLY at exactly that generation (the opening's
## own hold); the lease borrows it and never releases it. A second lease is refused while one is active.
func acquire_hold_lease(borrow_generation: int = -1) -> int:
	if _lease_token != 0:
		return 0
	if borrow_generation >= 0:
		if not brain.is_held() or _hold_owner != OWNER_EXTERNAL or _hold_gen != borrow_generation:
			return 0
		_lease_borrowed = true
	else:
		if not _hold_for(OWNER_ACTION):
			return 0
		_lease_borrowed = false
	_lease_next += 1
	_lease_token = _lease_next
	_lease_gen = _hold_gen
	return _lease_token


## True while `token` is the current lease and nothing touched the hold since it was taken.
func hold_lease_valid(token: int) -> bool:
	return token != 0 and token == _lease_token and _hold_gen == _lease_gen and brain.is_held()


## Ends the lease: its pose, hop, bob and preview are cleared and, when the lease owns the hold, the
## hold is released. A stale token does nothing (false), so it can never touch a newer resource.
func release_hold_lease(token: int) -> bool:
	if not hold_lease_valid(token):
		return false
	var borrowed: bool = _lease_borrowed
	_clear_lease()
	if not borrowed and _hold_owner == OWNER_ACTION:
		_release_own(OWNER_ACTION)
	_sync_pose()
	return true


## Forgets the lease and everything it showed (leased pose, hop, bob, preview). The hold is untouched.
func _clear_lease() -> void:
	_lease_token = 0
	_lease_borrowed = false
	_lease_gen = 0
	if _lease_motion or _motion_tween != null:
		_stop_lease_motion()
	if _preview_on:
		_preview_on = false
		refresh_leash_line()
	if _pose_leased:
		_pose_leased = false
		_action_pose = ""
		_sync_pose()


## Shows `pose` (a POSES id) while held. With a valid `token` it belongs to the lease and ends with it.
## Without a token it is an unleased pose (the opening's waiting pose): it survives leases and touches
## and ends with the next hold transition. False, nothing changed, for a bad pose, a free puppy, a stale
## token, or an unleased pose while a lease is active.
func set_action_pose(pose: String, token: int = 0) -> bool:
	if not pose in POSES or not brain.is_held():
		return false
	if token != 0:
		if not hold_lease_valid(token):
			return false
		_pose_leased = true
	else:
		if _lease_token != 0:
			return false
		_pose_leased = false
	_action_pose = pose
	_sync_pose()
	return true


## Clears the action pose. With a valid `token` it clears the lease's pose, without one only an unleased pose.
func clear_action_pose(token: int = 0) -> bool:
	if _action_pose.is_empty():
		return false
	if token != 0:
		if not hold_lease_valid(token) or not _pose_leased:
			return false
	elif _pose_leased:
		return false
	_action_pose = ""
	_pose_leased = false
	_sync_pose()
	return true


func get_action_pose() -> String:
	return _action_pose


## One hop of Body and FacingIndicator under the lease (the same height and timing as the playful hop).
## The tween is bound to this node, so a paused tree freezes it. False for a stale token or outside the tree.
func play_hop(token: int) -> bool:
	if not hold_lease_valid(token) or not is_inside_tree():
		return false
	_stop_lease_motion()
	var top: float = -data.get_timing("hop_px")
	_lease_motion = true
	_motion_tween = create_tween()
	_motion_tween.tween_method(_set_hop_offset, 0.0, top, HOP_UP_S)
	_motion_tween.tween_method(_set_hop_offset, top, 0.0, HOP_DOWN_S)
	_motion_tween.tween_callback(_end_lease_motion)
	return true


## `count` (1 to 6) small up-and-down bobs of `px` pixels (1 to 4) under the lease (a head-down eating or
## sniffing bob). Same rules as play_hop().
func play_bob(token: int, count: int = 2, px: float = 2.0) -> bool:
	if not hold_lease_valid(token) or not is_inside_tree():
		return false
	_stop_lease_motion()
	var depth: float = -clampf(px, 1.0, 4.0)
	_lease_motion = true
	_motion_tween = create_tween()
	for i: int in clampi(count, 1, 6):
		_motion_tween.tween_method(_set_hop_offset, 0.0, depth, BOB_HALF_S)
		_motion_tween.tween_method(_set_hop_offset, depth, 0.0, BOB_HALF_S)
	_motion_tween.tween_callback(_end_lease_motion)
	return true


## True while a leased hop or bob is running.
func is_lease_motion_running() -> bool:
	return _lease_motion and _motion_tween != null


func _end_lease_motion() -> void:
	_motion_tween = null
	_lease_motion = false
	_set_hop_offset(0.0)


## Kills a running leased hop or bob and puts Body and FacingIndicator back at rest.
func _stop_lease_motion() -> void:
	if _motion_tween != null and _motion_tween.is_valid():
		_motion_tween.kill()
	var raised: bool = _lease_motion or _motion_tween != null
	_motion_tween = null
	_lease_motion = false
	if raised and is_inside_tree():
		_set_hop_offset(0.0)


## Shows (or hides) the indoor leash line under the lease, whatever `leash.attached` says. It never
## persists: it ends with the lease. False for a stale token.
func set_leash_preview(token: int, on: bool) -> bool:
	if not hold_lease_valid(token):
		return false
	_preview_on = on
	refresh_leash_line()
	return true


## Starts a reaction of `kind` (curious / excited / uneasy) in any state and shows its emote now.
## Returns false (with a warning; nothing changed) for an unknown kind.
func react(kind: String) -> bool:
	var ok: bool = brain.react(kind)
	if ok:
		_stop_hop()  # the reaction is what's visible now, and describe() says so
	_sync_emote()
	_sync_pose()
	return ok


## A short observation of what the dog visibly does now (behavior.json describe text).
func describe() -> String:
	var shown_pose: String = _action_pose if _action_pose in POSES else _plan_pose
	if shown_pose in POSES and brain.get_state() != PuppyBrain.State.REACT:
		return data.describe("pose_" + shown_pose, dog_name if not dog_name.is_empty() else FALLBACK_NAME)
	return data.describe(brain.describe_key(), dog_name if not dog_name.is_empty() else FALLBACK_NAME)


## The UI facade: the injected `ui`, else the UI autoload.
func _ui_node() -> Node:
	return ui if is_instance_valid(ui) else UI


## The puppy's state: the injected `state`, else GameState.puppy.
func _puppy_state() -> PuppyState:
	return state if state != null else GameState.puppy


## NPC memory for read-only use: the injected `memory`, else one built on first use (defaults).
func _memory() -> NpcMemory:
	if memory == null:
		memory = NpcMemory.new()
	return memory


## True while the encounter owns the scene (see the header). Order: the injected probe (wins when
## valid), then the ancestor host's director, then the bounded root fallback.
func _encounter_active() -> bool:
	if encounter_probe.is_valid():
		return bool(encounter_probe.call())
	if not is_instance_valid(_encounter_host) or not _encounter_host.is_ancestor_of(self):
		_encounter_host = null
		var node: Node = get_parent()
		while node != null:
			if node.has_method("get_encounter_director"):
				_encounter_host = node
				break
			node = node.get_parent()
	if _encounter_host != null and _director_active(_encounter_host.call("get_encounter_director")):
		return true
	return _root_encounter_active()


## True when `director` is a live node whose is_active() says so.
func _director_active(director: Variant) -> bool:
	return is_instance_valid(director) and director.has_method("is_active") and bool(director.call("is_active"))


## The bounded fallback: only the DIRECT children of the tree root (no recursion, a handful of
## nodes, nothing cached). A Main that is not our ancestor (has get_encounter_director) is asked
## for its director; an EncounterController (has both is_active and get_session, published in
## docs/lanes/encounter.md) answers for itself. True if any says active.
func _root_encounter_active() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return false
	for child: Node in tree.root.get_children():
		if not is_instance_valid(child) or child == _encounter_host or child == self:
			continue
		if child.has_method("get_encounter_director"):
			if _director_active(child.call("get_encounter_director")):
				return true
		elif child.has_method("is_active") and child.has_method("get_session"):
			if bool(child.call("is_active")):
				return true
	return false


## The one guard for every new puppy-m2 behavior: the player's own puppy, encounter not active.
func _new_behavior_allowed() -> bool:
	return not npc_mode and not _encounter_active()


## --- Recognition emote (see the header) ----------------------------------------------------------

## The recognition subject id for a dog's name: lowercase, every non-alphanumeric to "_", leading digits and
## underscores trimmed. "" when the result is not a valid snake_case id.
static func recognition_subject(name_text: String) -> String:
	var out: String = ""
	for ch: String in name_text.to_lower():
		var code: int = ch.unicode_at(0)
		var alnum: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		out += ch if alnum else "_"
	var start: int = 0
	while start < out.length() and (out[start] == "_" or (out.unicode_at(start) >= 48 and out.unicode_at(start) <= 57)):
		start += 1
	out = out.substr(start)
	return out if NpcMemory.is_valid_id(out) else ""


## True while a recognition scan may run (every gate of the header, including "subordinate to every cue").
func _recognition_gates_open() -> bool:
	if not _new_behavior_allowed() or not is_instance_valid(_router):
		return false
	if not follow.is_follower_placed() or brain.is_held() or _discovery_busy:
		return false
	if brain.is_stressed() or brain.is_tired() or get_pose() != POSE_STAND:
		return false
	return brain.get_state() != PuppyBrain.State.REACT and brain.get_emote_kind().is_empty()


## The scan countdown: restarts it and, when the gates are open, scans (see the header).
func _tick_recognition() -> void:
	if _recog_cd > 0.0:
		return
	_recog_cd = float(needs.get_recognition("scan_every_s"))
	if _recognition_gates_open():
		_scan_recognition()


## One scan: the nearby subjects, the re-arm bookkeeping and at most one recognition emote.
func _scan_recognition() -> void:
	var nearby: Dictionary = _nearby_subjects()  # subject -> Manhattan distance, within the radius
	for subject: String in _recog:
		if not nearby.has(subject):
			_recog[subject]["out"] = true
	var rearm: float = float(needs.get_recognition("rearm_s"))
	var best: Dictionary = {}
	for subject: String in nearby:
		var entry: Variant = _recog.get(subject)
		if entry != null and not (bool(entry["out"]) and _clock - float(entry["at"]) >= rearm - EPSILON):
			continue  # recognized in this sighting, or not yet re-armed
		var level: String = _familiarity_level(subject)
		var emote: String = PuppyNeeds.recognition(level, needs)
		if emote.is_empty():
			continue
		var rank: int = RECOGNITION_LEVELS.find(level)
		var dist: int = int(nearby[subject])
		if not best.is_empty():
			var better: bool = dist < int(best["dist"]) or (dist == int(best["dist"]) and (rank > int(best["rank"]) \
					or (rank == int(best["rank"]) and subject < str(best["subject"]))))
			if not better:
				continue
		best = {"subject": subject, "dist": dist, "rank": rank, "emote": emote}
	if best.is_empty():
		return
	if react(str(best["emote"])):
		_recog[str(best["subject"])] = {"at": _clock, "out": false}


## subject -> Manhattan distance for every NPC person and NPC dog among the dog's siblings within the radius.
func _nearby_subjects() -> Dictionary:
	var out: Dictionary = {}
	var parent: Node = get_parent()
	if parent == null:
		return out
	var mine: Vector2i = get_mover().cell
	var radius: int = int(needs.get_recognition("radius_cells"))
	for sibling: Node in parent.get_children():
		if sibling == self or not is_instance_valid(sibling) or sibling.is_queued_for_deletion():
			continue
		var subject: String = ""
		var mover: Variant = null
		if sibling is Self:
			var other: Self = sibling as Self
			if not other.npc_mode:
				continue
			subject = recognition_subject(other.dog_name)
			mover = other.get_mover()
		elif sibling.has_method("get_npc_id") and sibling.has_method("get_mover"):
			subject = str(sibling.call("get_npc_id"))
			mover = sibling.call("get_mover")
		if subject.is_empty() or not NpcMemory.is_valid_id(subject) or not is_instance_valid(mover) \
				or not mover is GridMover or (mover as GridMover).get_grid() == null:
			continue
		var dist: int = WorldGrid.manhattan(mine, (mover as GridMover).cell)
		if dist <= radius and (not out.has(subject) or dist < int(out[subject])):
			out[subject] = dist
	return out


## The highest familiarity `subject` has across every record of GameState.npcs (read-only).
func _familiarity_level(subject: String) -> String:
	var best: int = 0
	var mem: NpcMemory = _memory()
	for key: Variant in GameState.npcs.keys():
		if not key is String or not NpcMemory.is_valid_id(key):
			continue
		best = maxi(best, RECOGNITION_LEVELS.find(mem.get_familiarity(key, subject)))
	return RECOGNITION_LEVELS[best]


## --- Kneel to reassure (see the header) ----------------------------------------------------------

## The seconds left on the kneel cooldown, 0 when ready.
func get_kneel_cooldown() -> float:
	return _kneel_cd


## Kneels to reassure the puppy now (see the header). True only when a relief was applied: false when
## a gate fails or the cooldown is running (no feedback from here, that belongs to the key press).
func kneel() -> bool:
	if _kneel_cd > 0.0 or not _kneel_gates_open():
		return false
	var puppy: PuppyState = _puppy_state()
	puppy.apply({"stress": -PuppyNeeds.kneel_relief(puppy.bond, needs)})
	_face_leader()
	react("happy")
	_ui_node().call("toast", data.get_kneel_text(puppy.temperament_id, _kneel_name()))
	_kneel_cd = float(needs.get_kneel("cooldown_s"))
	return true


## The decision for one input event. True when the kneel acted and the event is to be marked handled.
## Everything else (not a fresh `interact` press, a gate, a facing target) returns false untouched.
func _on_interact_event(event: InputEvent) -> bool:
	if not event.is_action_pressed(&"interact", false):
		return false
	if not _kneel_gates_open():
		return false
	var leader: GridMover = follow.get_leader()
	var world: Node = Interactable.world_of(leader)
	if world == null and is_instance_valid(_router):
		world = _router.call("get_world")
	if Interactable.find_at(world, leader.cell + leader.facing) != null:
		return false  # a prop, an NPC or a door in front always wins
	if _kneel_cd > 0.0:
		_kneel_feedback()
		return true
	return kneel()


## Every gate the kneel shares between the key and kneel() (not the cooldown, not the facing priority).
func _kneel_gates_open() -> bool:
	if GameState.is_input_locked() or not _new_behavior_allowed():
		return false
	if brain.is_held() or not follow.is_follower_placed():
		return false
	var leader: GridMover = follow.get_leader()
	if leader.is_moving():
		return false
	var met: Variant = GameState.get_flag(MET_PUPPY_FLAG, false)
	if not (met is bool and met):
		return false
	return WorldGrid.manhattan(get_mover().cell, leader.cell) <= int(needs.get_kneel("range_cells"))


## The cooling-down answer: the dog turns to the player and, at most once per feedback_every_s, a
## short non-numeric line. No stat, no cooldown change, no emote.
func _kneel_feedback() -> void:
	_face_leader()
	if _kneel_feedback_cd > 0.0:
		return
	_kneel_feedback_cd = float(needs.get_kneel("feedback_every_s"))
	_ui_node().call("toast", data.get_kneel_cooling(_puppy_state().temperament_id, _kneel_name()))


func _face_leader() -> void:
	_turn(facing_toward(get_mover().cell, follow.get_leader().cell))


func _kneel_name() -> String:
	return dog_name if not dog_name.is_empty() else FALLBACK_NAME


## Walking Energy (see the header): one step outdoors costs the puppy walk_cost_per_step Energy.
func _on_player_moved(_cell: Vector2i) -> void:
	var started_in_encounter: bool = _step_started_in_encounter
	_step_started_in_encounter = false
	if started_in_encounter or not _new_behavior_allowed() or not is_instance_valid(_router):
		return
	if not follow.is_follower_placed() or brain.is_held():
		return
	var cost: float = PuppyNeeds.walk_cost(str(_router.call("get_current_scene_id")), needs)
	if cost > 0.0:
		_puppy_state().apply({"energy": -cost})


## Listens to `mover`'s step_started once (guarded), dropping a previous, different source first.
func _watch_player_steps(mover: Object) -> void:
	if mover != null and mover == _step_source and is_instance_valid(mover):
		if not mover.is_connected(&"step_started", _on_player_step_started):
			mover.connect(&"step_started", _on_player_step_started)
		return
	_unwatch_player_steps()
	if is_instance_valid(mover) and mover.has_signal(&"step_started"):
		_step_source = mover
		mover.connect(&"step_started", _on_player_step_started)


func _unwatch_player_steps() -> void:
	if is_instance_valid(_step_source) and _step_source.is_connected(&"step_started", _on_player_step_started):
		_step_source.disconnect(&"step_started", _on_player_step_started)
	_step_source = null
	_step_started_in_encounter = false


## A player step starts: remember whether the encounter was active (see the header).
func _on_player_step_started(_from: Vector2i, _to: Vector2i) -> void:
	_step_started_in_encounter = _encounter_active()


## Feeds the brain's conditions (see the header): the hysteresis levels from the puppy's stats
## while new behavior is allowed, else (false, false) and the stored levels reset.
func _update_conditions() -> void:
	if not _new_behavior_allowed():
		_levels = {"stressed": false, "tired": false}
		brain.set_conditions(false, false)
		if not npc_mode:
			# The needs behavior is suspended while the encounter is active: a lie down already in
			# progress ends now (stay_close is a native idle action, left alone). A homecoming's lie_down
			# is a plan pose, a different mechanism, and is untouched.
			brain.end_activity("lie_down")
			_sync_pose()
		return
	var puppy: PuppyState = _puppy_state()
	_levels = PuppyNeeds.update_levels(_levels, puppy.stress, puppy.energy, needs)
	brain.set_conditions(bool(_levels["stressed"]), bool(_levels["tired"]))


## The pose now (see the header): one of POSES.
func get_pose() -> String:
	if npc_mode:
		return POSE_STAND
	if brain.get_base_state() == PuppyBrain.State.IDLE and brain.get_activity() == "lie_down":
		return POSE_LIE_DOWN
	if _action_pose in POSES:
		return _action_pose
	if _plan_pose in POSES:
		return _plan_pose
	return POSE_STAND


## Emits pose_changed once if get_pose() differs from the last reported pose, and updates PoseCue.
func _sync_pose() -> void:
	var pose: String = get_pose()
	if pose == _last_pose:
		return
	_last_pose = pose
	_refresh_pose_cue()
	pose_changed.emit(pose)


## Builds the PoseCue child (see the header): above Body, below FacingIndicator and Emote.
func _build_pose_cue() -> void:
	if _pose_cue != null:
		return
	var cue := ColorRect.new()
	cue.name = POSE_CUE_NAME
	cue.position = POSE_CUE_POSITION
	cue.size = POSE_CUE_SIZE
	cue.color = POSE_CUE_COLOR
	cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cue.visible = false
	add_child(cue)
	move_child(cue, get_body().get_index() + 1)
	_pose_cue = cue
	_refresh_pose_cue()


## PoseCue is visible only for a non-stand pose with pose_cue_enabled on.
func _refresh_pose_cue() -> void:
	if _pose_cue != null:
		_pose_cue.visible = pose_cue_enabled and _last_pose != POSE_STAND


## Builds the LeashLine child for the player's puppy (see the header). An NPC dog gets none.
func _build_leash_line() -> void:
	if _leash_line != null or npc_mode:
		return
	var line := Node2D.new()
	line.set_script(LeashLine)
	line.name = LeashLine.NODE_NAME
	line.visible = false
	add_child(line)
	if _pose_cue != null:
		move_child(line, _pose_cue.get_index())  # above Body, below PoseCue, FacingIndicator and Emote
	_leash_line = line


func _remove_leash_line() -> void:
	if _leash_line == null:
		return
	var line: Node2D = _leash_line
	_leash_line = null
	if line.get_parent() == self:
		remove_child(line)
	line.queue_free()


## Re-evaluates the LeashLine now (it also does so every frame). A no-op without a line.
func refresh_leash_line() -> void:
	if is_instance_valid(_leash_line):
		_leash_line.call("refresh")


## The player's actor, the LeashLine's far end (see the header), or null. Never needs the puppy to be
## following: it is stable while HELD. Read-only.
func get_leash_anchor() -> Node2D:
	if is_instance_valid(_router):
		var player: Node2D = _router.call("get_player") as Node2D
		if is_instance_valid(player) and player != self:
			return player
	for leader: Variant in [_held_leader, follow.get_leader()]:
		if is_instance_valid(leader):
			var actor: Node2D = (leader as Node).get_parent() as Node2D
			if is_instance_valid(actor) and actor != self:
				return actor
	return null


## True when the outdoor leash line is shown right now (see the header for the full list).
func is_leash_line_visible() -> bool:
	if _preview_on and _lease_token != 0 and not npc_mode and leash_line_enabled and get_mover().get_grid() != null:
		var preview_anchor: Node2D = get_leash_anchor()
		return preview_anchor != null and preview_anchor.is_inside_tree()  # the action-owned preview: indoors, whether or not the leash is attached
	if npc_mode or not leash_line_enabled or not Leash.is_attached(leash_state):
		return false
	if get_mover().get_grid() == null or not is_instance_valid(_router):
		return false
	if not _router.has_method("get_current_scene_id"):
		return false
	if not str(_router.call("get_current_scene_id")) in needs.get_outdoor_scenes():
		return false
	var anchor: Node2D = get_leash_anchor()
	return anchor != null and anchor.is_inside_tree()


func _held_step(target: Vector2i, toward: bool) -> bool:
	var mover: GridMover = get_mover()
	if not brain.is_held() or mover.get_grid() == null or mover.is_moving():
		return false
	var here: int = WorldGrid.manhattan(mover.cell, target)
	var first: Vector2i = Vector2i.ZERO
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		var d: int = WorldGrid.manhattan(mover.cell + dir, target)
		if (toward and d >= here) or (not toward and d <= here):
			continue
		if first == Vector2i.ZERO:
			first = dir
		if not mover.get_grid().is_blocked(mover.cell + dir, self):
			brain.set_held_action("approach" if toward else "retreat")
			return mover.try_step(dir)
	if first == Vector2i.ZERO:
		return false
	_turn(first)
	brain.set_held_action("approach" if toward else "retreat")
	return false


## Ends a hold without re-binding (a re-bind follows): brain back to FOLLOW, leader forgotten.
func _end_hold() -> void:
	_held_leader = null
	_plan_pose = ""
	_clear_hold_owner()
	if brain.is_held():
		_bump_hold()
		_action_pose = ""
		brain.release()
		_sync_emote()
	_sync_pose()


func _sniff_out(index: int) -> void:
	var mover: GridMover = get_mover()
	var cell: Vector2i = PuppyBrain.choose_sniff_cell(mover.get_grid(), mover.cell, follow.get_leader().cell,
			follow.excluded_cells, self, index)
	if cell == NO_CELL:
		_turn(WorldGrid.DIRECTIONS_4[posmod(index, WorldGrid.DIRECTIONS_4.size())])
		brain.sniff_result(false)
		return
	var rest: Vector2i = mover.cell
	var started: bool = _own_try_step(cell - mover.cell)
	_rest_cell = rest if started else NO_CELL
	brain.sniff_result(started)


func _sniff_back() -> void:
	var mover: GridMover = get_mover()
	var rest: Vector2i = _rest_cell
	_rest_cell = NO_CELL
	# Taken meanwhile (or no way back): stay, trail-follow picks the dog up on the leader's next
	# step. The sniff is over either way.
	if rest == NO_CELL or not TrailFollow.is_adjacent(mover.cell, rest) \
			or mover.get_grid().is_blocked(rest, self):
		brain.end_activity("sniff")
		return
	_sniff_back_step = true  # set first: outside the tree the step finishes inside try_step
	if not _own_try_step(rest - mover.cell):
		_sniff_back_step = false
		brain.end_activity("sniff")


## A step this node starts for a sniff (out or back). TrailFollow sees any follower step it didn't
## start as a swap: it clears its trail and bumps its generation. That is safe here only because
## the brain emits sniff actions while the trail is empty and the leader is still (IDLE, settled).
## A future autonomous state that moves the dog (e.g. off-leash ROAM, OQ-G15) must keep that
## invariant or unbind follow first.
func _own_try_step(dir: Vector2i) -> bool:
	_starting_own_step = true
	var started: bool = get_mover().try_step(dir)
	_starting_own_step = false
	return started


## Turns in place to `dir` (no grid move). Ignored for a non-direction or while mid-step.
func _turn(dir: Vector2i) -> void:
	var mover: GridMover = get_mover()
	if not GridMover.is_direction(dir) or mover.is_moving():
		return
	mover.place(mover.cell, dir)


func _hop() -> void:
	_kill_hop_tween()
	if not is_inside_tree():
		brain.end_activity("hop")  # no tween outside the tree: the hop is over at once
		return
	var top: float = -data.get_timing("hop_px")
	_hop_tween = create_tween()
	_hop_tween.tween_method(_set_hop_offset, 0.0, top, HOP_UP_S)
	_hop_tween.tween_method(_set_hop_offset, top, 0.0, HOP_DOWN_S)
	_hop_tween.tween_callback(_end_hop)


func _end_hop() -> void:
	_hop_tween = null
	_reaction_hop = false
	_set_hop_offset(0.0)
	brain.end_activity("hop")


## Kills a running hop tween and puts Body and FacingIndicator back at rest.
func _kill_hop_tween() -> void:
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
	_hop_tween = null
	_reaction_hop = false
	_set_hop_offset(0.0)


## Stops a hop in progress (tween killed, both nodes at rest) and tells the brain it is over.
func _stop_hop() -> void:
	if _hop_tween == null and _hop_offset == 0.0:
		return
	var running: bool = _hop_tween != null
	_kill_hop_tween()
	if running:
		brain.end_activity("hop")


## Raises Body and FacingIndicator by `offset` (<= 0) from their rest positions.
func _set_hop_offset(offset: float) -> void:
	_hop_offset = offset
	get_body().position = _body_rest + Vector2(0.0, offset)
	_update_indicator(get_mover().facing)


func _sync_emote() -> void:
	var label: Label = get_node("Emote") as Label
	var kind: String = brain.get_emote_kind()
	if not kind.is_empty():
		label.text = data.get_emote(kind)
	label.visible = not kind.is_empty()


func _on_dog_step_started(_from: Vector2i, _to: Vector2i) -> void:
	_own_step = _starting_own_step


func _on_dog_step_finished(_cell: Vector2i) -> void:
	_own_step = false
	if _disc_step_pending and _discovery_live():
		_disc_step_pending = false
		if _disc_phase == DiscoveryPhase.STEP_OUT:
			_disc_phase = DiscoveryPhase.SNIFF
			_disc_timer = data.get_timing("sniff_s")
			react(_disc_go_emote)
		elif _disc_phase == DiscoveryPhase.STEP_BACK:
			_end_discovery(false)  # back on the rest cell: the investigation is over
		return
	if _sniff_back_step:
		_sniff_back_step = false
		brain.end_activity("sniff")  # back on the rest cell: the sniff is over


func _on_scene_changed(_scene_id: String) -> void:
	# Only our router's swap (it is still transitioning when it emits).
	if is_instance_valid(_router) and _router.call("is_transitioning"):
		_clear_lease()  # a lease never survives a scene change (an external hold's generation is untouched)
		if brain.is_held() and _hold_owner in INTERNAL_OWNERS:
			_cancel_sequences()
			_release_own(_hold_owner)  # this lane's own hold ends here; then it is placed as a follower
		if brain.is_held():
			_place_held_in_world()  # stays HELD and unbound; only release() leaves HELD
			_sync_pose()
			return
		# Re-binding resets the trail.
		if follow_player() and not npc_mode:
			react(brain.get_reaction_emote())  # arrival reaction (placeholder, see the header)
		_sync_pose()


## Interaction listener: a discovery gets its own single reaction path, everything else the notice
## reaction (placeholder, see the header).
func _on_interaction_requested(target: Node) -> void:
	if target != null and is_instance_valid(target) and target.is_in_group(DISCOVERY_GROUP):
		_on_discovery_requested(target)
		return  # a discovery never also runs the notice reaction below
	if npc_mode or brain.is_held() or not follow.is_follower_placed():
		return
	if target == null or not is_instance_valid(target):
		return
	var cells: Array[Vector2i] = target_cells(target)
	if cells.is_empty():
		return
	var mover: GridMover = get_mover()
	if WorldGrid.manhattan(mover.cell, cells[0]) > follow.leash_max:
		return
	_turn(facing_toward(mover.cell, cells[0]))  # no-op mid-step or on the dog's own cell
	react(brain.get_reaction_emote())


## A discovery target was interacted with: validate it, then react (see the header). Never throws.
func _on_discovery_requested(target: Node) -> void:
	if npc_mode:
		return  # NPC dogs never react to discoveries
	var raw_id: Variant = target.get("interaction_id")
	var id: String = raw_id if raw_id is String else ""
	if id.is_empty() or target_cells(target).is_empty():
		push_warning("DogController: discovery %s has no interaction_id or no cell; ignored" % target.get_path())
		return
	_react_to_discovery(target)


## The watch reaction to a validated discovery (see the header). True when it acted, false (nothing
## changed) when a gate failed.
func _react_to_discovery(target: Node) -> bool:
	if not _new_behavior_allowed() or _discovery_busy:
		return false
	if brain.is_held() or not follow.is_follower_placed():
		return false
	var cells: Array[Vector2i] = target_cells(target)
	if cells.is_empty():
		return false
	var mover: GridMover = get_mover()
	if WorldGrid.manhattan(mover.cell, cells[0]) > follow.leash_max:
		return false
	var puppy: PuppyState = _puppy_state()
	var plan: Dictionary = PuppyNeeds.discovery_plan(puppy.confidence, brain.is_stressed(), puppy.temperament_id, needs)
	_turn(facing_toward(mover.cell, cells[0]))  # no-op mid-step or on the dog's own cell
	if not react(str(plan["watch_emote"])):
		return false
	if bool(plan["hop"]):
		_hop()  # after react(): react() stops a running hop
		_reaction_hop = _hop_tween != null
	if bool(plan["go"]):
		_start_investigation(target, plan)
	return true


## The investigation of a discovery whose plan says `go` (see the header): takes the hold and records the
## sequence; tick() and the step_finished handler run it. Nothing happens when the puppy is already held.
func _start_investigation(target: Node, plan: Dictionary) -> void:
	var raw_id: Variant = target.get("interaction_id")
	var cells: Array[Vector2i] = target_cells(target)
	if not raw_id is String or (raw_id as String).is_empty() or cells.is_empty():
		return
	if not _hold_for(OWNER_DISCOVERY):
		return
	_discovery_busy = true
	_disc_id = raw_id
	_disc_cell = cells[0]
	_disc_rest = get_mover().cell
	_disc_seq = _seq_id
	_disc_phase = DiscoveryPhase.DELAY
	_disc_timer = float(plan["watch_s"])
	_disc_elapsed = 0.0
	_disc_go_emote = str(plan["go_emote"])
	_disc_step_pending = false
	_disc_rewarded = false
	if bool(plan["hop"]):
		_hop()  # taking the hold stopped the watch hop; it is part of the playful reaction
		_reaction_hop = _hop_tween != null


## True while the investigation record is the live sequence and this lane owns the hold.
func _discovery_live() -> bool:
	return _discovery_busy and _disc_seq == _seq_id and brain.is_held() and _hold_owner == OWNER_DISCOVERY


## Forgets the investigation record (never touches the hold).
func _clear_discovery() -> void:
	_discovery_busy = false
	_disc_id = ""
	_disc_cell = NO_CELL
	_disc_rest = NO_CELL
	_disc_seq = -1
	_disc_phase = DiscoveryPhase.NONE
	_disc_timer = 0.0
	_disc_elapsed = 0.0
	_disc_go_emote = ""
	_disc_step_pending = false
	_disc_rewarded = false


## Ends a live investigation: gives this lane's own hold back (never anyone else's) and clears the record.
## `shrug` is the BLOCKED answer: a short `curious` reaction, nothing written.
func _end_discovery(shrug: bool) -> void:
	_release_own(OWNER_DISCOVERY)
	_clear_discovery()
	if shrug:
		react("curious")


## Advances the investigation by `dt` (see the header). Runs at the top of every tick(), before the brain.
func _tick_discovery(dt: float) -> void:
	if not _discovery_busy:
		return
	if not _discovery_live():
		_clear_discovery()  # a stale record (nothing cancelled it): never act on it
		return
	if _encounter_active() or not _leader_within_leash():
		_end_discovery(false)
		return
	_disc_elapsed += dt
	if _disc_elapsed > needs.get_discovery("max_total_s"):
		_end_discovery(not _disc_rewarded)  # BLOCKED, unless the reward already stands
		return
	match _disc_phase:
		DiscoveryPhase.DELAY:
			_disc_timer -= dt
			if _disc_timer <= EPSILON:
				_begin_step_out()
		DiscoveryPhase.SNIFF:
			_disc_timer -= dt
			if _disc_timer <= EPSILON:
				_finish_sniff()


## The player (the remembered leader) is still there and within the leash of the dog.
func _leader_within_leash() -> bool:
	var leader: GridMover = _held_leader
	if not is_instance_valid(leader) or leader.get_grid() == null:
		return false
	return WorldGrid.manhattan(get_mover().cell, leader.cell) <= follow.leash_max


## DELAY is over: the one step toward the discovery. A dog still finishing its previous step waits for it.
func _begin_step_out() -> void:
	var mover: GridMover = get_mover()
	if mover.is_moving():
		return  # try again next tick (max_total_s bounds the wait)
	var grid: WorldGrid = mover.get_grid()
	if grid == null:
		_end_discovery(true)
		return
	if WorldGrid.manhattan(mover.cell, _disc_cell) <= 1:
		# Already beside the discovery: no step, not blocked. Sniff in place (the rest cell is this cell,
		# so STEP_BACK has nothing to do and the sequence ends right after the reward).
		_turn(facing_toward(mover.cell, _disc_cell))
		brain.set_held_action("approach")
		_disc_phase = DiscoveryPhase.SNIFF
		_disc_timer = data.get_timing("sniff_s")
		react(_disc_go_emote)
		return
	var cell: Vector2i = PuppyBrain.choose_investigate_cell(grid, mover.cell, _held_leader.cell,
			follow.excluded_cells, self, _disc_cell)
	if cell == NO_CELL:
		_end_discovery(true)
		return
	_disc_phase = DiscoveryPhase.STEP_OUT
	brain.set_held_action("approach")
	_disc_step_pending = true  # set first: outside the tree the step finishes inside try_step
	if not mover.try_step(cell - mover.cell):
		_disc_step_pending = false
		_end_discovery(true)


## The sniff is over: the reward in ONE synchronous block (the live check above is this same tick), then
## the way back. The flag and Confidence are written here and nowhere else.
func _finish_sniff() -> void:
	if not _discovery_live():
		return
	var flag: String = DISCOVERED_FLAG_PREFIX + _disc_id
	var done: Variant = GameState.get_flag(flag, false)
	if not (done is bool and done):
		GameState.set_flag(flag, true)
		_puppy_state().apply({"confidence": needs.get_discovery("confidence_gain")})
	_disc_rewarded = true
	_begin_step_back()


## Back to the rest cell if it is adjacent and free, else the investigation just ends here.
func _begin_step_back() -> void:
	_disc_phase = DiscoveryPhase.STEP_BACK
	brain.set_held_action("retreat")
	var mover: GridMover = get_mover()
	var grid: WorldGrid = mover.get_grid()
	var rest: Vector2i = _disc_rest
	if grid == null or mover.is_moving() or rest == NO_CELL or not TrailFollow.is_adjacent(mover.cell, rest) \
			or grid.is_blocked(rest, self):
		_end_discovery(false)
		return
	_disc_step_pending = true  # set first: outside the tree the step finishes inside try_step
	if not mover.try_step(rest - mover.cell):
		_disc_step_pending = false
		_end_discovery(false)


## --- Homecoming (see the header) -----------------------------------------------------------------

## The homecoming of day-flow: choose, hold, walk, pose (see the header). The pose id, or "" when it
## could not run (nothing changed).
func play_homecoming() -> String:
	if not _new_behavior_allowed():
		return ""
	if _homecoming_live():
		return _home_pose  # a second call: the same plan, nothing restarts
	var mover: GridMover = get_mover()
	if mover.get_grid() == null:
		return ""  # unplaced
	var puppy: PuppyState = _puppy_state()
	var plan: Dictionary = PuppyNeeds.homecoming(puppy.stress, puppy.energy, puppy.temperament_id, needs)
	var pose: String = str(plan["pose"])
	if not pose in POSES:
		return ""
	if not _hold_for(OWNER_HOMECOMING):
		push_warning("DogController.play_homecoming: the puppy is already held by someone else; nothing done")
		return ""
	var route: Dictionary = _homecoming_route(str(plan["place"]))
	var path: Array[Vector2i] = route["path"]
	_home_seq = _seq_id
	_home_pose = pose
	_home_emote = str(plan["emote"])
	_home_bed = route["bed"]
	_home_path = path.slice(1)
	_home_elapsed = 0.0
	_home_cap = float(maxi(_home_path.size(), needs.get_homecoming("max_steps"))) * 3.0 * mover.step_time + 2.0
	_home_busy = true
	if _home_path.is_empty() and not mover.is_moving():
		_finish_homecoming(true)  # no walk needed
	return pose


## The unit direction from the puppy's cell to the bed while it rests at the bed's resting cell, else
## Vector2i.ZERO (see the header).
func get_rest_toward() -> Vector2i:
	if _home_rest_bed == NO_CELL or _home_busy or not _homecoming_live():
		return Vector2i.ZERO
	var cell: Vector2i = get_mover().cell
	if WorldGrid.manhattan(cell, _home_rest_bed) != 1:
		return Vector2i.ZERO
	return _home_rest_bed - cell


## True while a homecoming plan (walking or posed) is the live sequence and this lane owns the hold.
func _homecoming_live() -> bool:
	return not _home_pose.is_empty() and _home_seq == _seq_id and brain.is_held() and _hold_owner == OWNER_HOMECOMING


## Forgets the homecoming record and its plan pose (never touches the hold).
func _clear_homecoming() -> void:
	if not _home_pose.is_empty():
		_plan_pose = ""
	_home_busy = false
	_home_seq = -1
	_home_pose = ""
	_home_emote = ""
	_home_path = []
	_home_bed = NO_CELL
	_home_rest_bed = NO_CELL
	_home_elapsed = 0.0
	_home_cap = 0.0


## The path (the dog's own cell first) to the plan's place, and the bed cell when it ends at the bed's resting
## cell (else NO_CELL). Falls back to beside the player, and to standing still.
func _homecoming_route(place: String) -> Dictionary:
	var mover: GridMover = get_mover()
	var grid: WorldGrid = mover.get_grid()
	var leader: GridMover = null
	if is_instance_valid(_held_leader) and _held_leader.get_grid() == grid:
		leader = _held_leader
	var avoid: Array[Vector2i] = _homecoming_avoid(leader)
	if place == PuppyNeeds.PLACE_BED:
		var bed: Vector2i = _bed_cell()
		if bed != NO_CELL:
			var goals: Array[Vector2i] = []
			for dir: Vector2i in WorldGrid.DIRECTIONS_4:
				var cell: Vector2i = bed + dir
				if grid.in_bounds(cell) and not grid.is_solid(cell) and not cell in avoid:
					goals.append(cell)
			var walls: Array[Vector2i] = avoid.duplicate()
			walls.append(bed)  # the bed tile is never entered, even if a map left it walkable
			var path: Array[Vector2i] = DogPath.shortest_path(grid, mover.cell, goals, self, walls,
					needs.get_homecoming("max_steps"))
			if not path.is_empty():
				return {"path": path, "bed": bed}
	var here: Array[Vector2i] = [mover.cell]
	if leader == null or WorldGrid.manhattan(mover.cell, leader.cell) <= 1:
		return {"path": here, "bed": NO_CELL}
	var beside: Array[Vector2i] = []
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		var cell: Vector2i = leader.cell + dir
		if grid.in_bounds(cell) and not grid.is_solid(cell) and not cell in avoid:
			beside.append(cell)
	var to_player: Array[Vector2i] = DogPath.shortest_path(grid, mover.cell, beside, self, avoid)
	return {"path": to_player if not to_player.is_empty() else here, "bed": NO_CELL}


## Cells the homecoming never walks into or rests on: doors and the leader's cell.
func _homecoming_avoid(leader: GridMover) -> Array[Vector2i]:
	var out: Array[Vector2i] = follow.excluded_cells.duplicate()
	var world: Node = _current_world()
	if world != null:
		for cell: Vector2i in door_cells(world):
			if not cell in out:
				out.append(cell)
	if leader != null and not leader.cell in out:
		out.append(leader.cell)
	return out


## The world the dog stands in: a node above it with get_grid and get_marker_cells, else the router's.
func _current_world() -> Node:
	var world: Node = Interactable.world_of(self)
	if world == null and is_instance_valid(_router):
		world = _router.call("get_world")
	return world


## The first cell of the world's `object:bed` marker, or NO_CELL when there is no world or no marker.
func _bed_cell() -> Vector2i:
	var world: Node = _current_world()
	if world == null or not world.has_method("get_marker_cells"):
		return NO_CELL
	var cells: Variant = world.call("get_marker_cells", BED_MARKER)
	if cells is Array and not (cells as Array).is_empty() and cells[0] is Vector2i:
		return cells[0]
	return NO_CELL


## Advances the walk by `dt` (see the header). Runs in tick() beside the discovery.
func _tick_homecoming(dt: float) -> void:
	if not _home_busy:
		return
	if not _homecoming_live():
		_clear_homecoming()  # a stale record (nothing cancelled it): never act on it
		return
	if _encounter_active():
		_release_own(OWNER_HOMECOMING)
		return
	_home_elapsed += dt
	if _home_elapsed > _home_cap:
		_finish_homecoming(false)
		return
	var mover: GridMover = get_mover()
	if mover.is_moving():
		return
	if _home_path.is_empty():
		_finish_homecoming(true)
		return
	brain.set_held_action("approach")
	var next: Vector2i = _home_path[0]
	if not mover.try_step(next - mover.cell):
		_finish_homecoming(false)  # refused or blocked: pose where it stands
		return
	_home_path.remove_at(0)


## The walk is over: pose the dog (where it stands when it did not arrive) and show the emote.
func _finish_homecoming(arrived: bool) -> void:
	_home_busy = false
	_home_path = []
	brain.set_held_action("hold")
	if arrived and _home_bed != NO_CELL:
		_turn(facing_toward(get_mover().cell, _home_bed))
		_home_rest_bed = _home_bed
	_plan_pose = _home_pose
	if not _home_emote.is_empty():
		react(_home_emote)
	_sync_pose()


func _on_brain_state_changed(old_state: int, new_state: int) -> void:
	behavior_changed.emit(old_state, new_state)


func _update_indicator(dir: Vector2i) -> void:
	var indicator: Control = get_node("FacingIndicator") as Control
	indicator.position = Vector2(dir) * INDICATOR_OFFSET - indicator.size * 0.5 + Vector2(0.0, _hop_offset)
