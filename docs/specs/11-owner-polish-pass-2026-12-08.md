# Puppy Companion RPG: Owner Decisions, First-Outing Polish Pass (2026-12-08)

> Source of truth from the project owner (given 2026-12-08 after the owner's full normal-game playtest of integrated main b7ec6ea;
> recorded verbatim by the coordinator). It reopens `camera-fix` (the 07 §2 condition is met: the southern shake recurred and was
> recorded) and authorizes the five polish lanes below. It does not override unrelated requirements; sprite-size contracts, a major
> visual-direction change, public release and spending money stay reserved owner decisions. Do not edit. Record deviations in
> `docs/DECISIONS.md` and open points in `docs/OPEN_QUESTIONS.md`. Evidence: `/Users/ray/dev/puppy-companion-evidence/` (outside the repo).

---

The overnight integration is complete, and I have now played the full game. Start a coordinated final polish pass based on my feedback below. Manage the lanes, worktrees, tasks, QA, evidence and integration yourself, using the established coordinator/worker setup.

The goal is a presentable, enjoyable first outing: create your character and puppy, prepare at home, explore, meet the neighbors, return home, and receive meaningful feedback. Finish this experience before adding more content.

## My playtest findings

- I completed the game. Audio and sound effects were good, Settings worked, and the NPC interactions generally behaved as programmed.
- Character and puppy visuals felt blurry/coarse and insufficiently expressive. Improve overall artwork and animation quality, as well as readability.
- Home dialogue described actions that never visibly happened: tumbling into my lap, chasing a ball, spinning at the leash, eating, etc. The sprites mostly stood still.
- The southern camera shake recurred, and I recorded it. This now meets the condition for reopening camera-fix.
- Emma and Mrs. Wilson gathered near me and competed for attention. Keep them roaming naturally, but give them different routes, stopping places and coverage of the neighborhood. Do not solve this by making them stationary.
- The ending felt generic. It should explain what happened to MY puppy, how my decisions affected it, and what I could try differently.

## Evidence on this Mac

Videos:
- /Users/ray/Desktop/Screen Recording 2026-12-08 at 11.09.08 AM.mov
- /Users/ray/Desktop/Screen Recording 2026-12-08 at 11.10.35 AM.mov

Screenshots:
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.02.09 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.02.31 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.03.07 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.03.34 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.04.13 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.05.06 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.05.58 AM.png
- /Users/ray/Desktop/Screenshot 2026-12-08 at 11.06.52 AM.png

Resolve filenames from disk if the spaces differ. Inspect the original recordings, not only screenshots.

Camera reproduction: go to the southern neighborhood boundary shown in the videos and move up and down repeatedly, approaching and retreating from the bottom edge. Use the recorded display configuration. The coordination reviewer measured repeated approximately six-recorded-pixel vertical background jumps in the second clip; this confirms the symptom, not its cause.

Consult the existing Puppy RPG coordination chat through the established bridge if you need evidence or clarification. Its chat ID is:
01a1c80a-75b4-7c12-a32b-1640897374d8

## Organize five implementation lanes

Choose slugs after inspecting current ownership and worktrees. Each lane needs small tasks and concrete acceptance criteria.

1. CAMERA STABILITY
Reproduce the recorded shake, diagnose it, and fix it. Check southern-edge movement, stops, reversals, map limits, window resizing, indoor/outdoor transitions and the recorded fullscreen configuration. Preserve crisp scaling. Close only with before/after evidence and appropriate regression coverage.

2. NPC ROUTES AND CONVERSATION PRIORITY
Give Emma and Mrs. Wilson distinct natural roaming routes and stopping places—for example, different sides of the road, with movement between areas. Preserve encounter staging, companion behavior, discoveries and accessible paths.
Suppress unrelated greeting bubbles during another conversation or encounter, and prevent competing greetings or a burst of stale greetings afterwards. NPCs should remain believable moving characters. Repeated approaches, talks, cooldowns and scene re-entry must work.

3. CHARACTER AND ANIMATION QUALITY
Check scaling/filtering and the actual source artwork separately. Improve human and puppy artwork, silhouettes, expressions, directional consistency and movement quality. This is broader than adding action triggers.
First produce one representative human and puppy sample in the running game, standing and moving at actual gameplay scale. Send it to the coordination chat for mandatory review before applying the standard across the cast. Include the preview for my review too. Preserve the existing designs and approved direction; do not automatically enlarge sprites or start another broad sourcing exercise.

4. VISIBLE ACTIONS AND HOME PREPARATION
Implement short, readable sequences for first meeting, feeding, leash attachment, toy play, rest and puppy social interaction.
Examples: approach the bowl and eat; show the bowl changing appropriately; remove the leash from its hook and visibly attach it; roll a visible ball and have the puppy chase it; make approach, hesitation, contact and retreat distinguishable.
Keep narration synchronized with the action actually shown. Use modest sequences that fit this game rather than elaborate cutscenes.
Make the preparation path clear: meet puppy, breakfast, leash, then outside. Retain contextual interaction cues and add unobtrusive progress guidance if useful.
Preserve once-only rewards, grid occupancy, cancellation, pause behavior, scene changes and lock cleanup.

5. CONSEQUENCE-BASED REFLECTION
Use recorded events to explain:
- what the puppy experienced;
- what I chose;
- how the puppy responded;
- what changed and what to try next.

Distinguish a comfortable greeting, hesitation, being overwhelmed, recovery, observation, giving space and declining. Make helpful versus unhelpful decisions understandable through consequences. Respectful boundaries remain valid choices.
Keep raw stats and temperament hidden. Do not invent emotions, contact, familiarity or recovery that was never recorded. Keep the player’s puppy distinct from Cooper.
Improve the ending’s presentation as needed so it feels like a satisfying conclusion. Do not invent a new currency, progression system or extra reward economy without a separate scoped decision.

## Execution and coordination

- Start camera, NPC routes and the character-quality sample in parallel.
- Action logic may be prepared early, but final action visuals depend on the approved visual standard.
- Reflection can proceed independently when a slot is available.
- At most three implementation lanes active. Serialize heavy Godot tests and captures.
- Publish interfaces and coordinate shared files before editing them. Preserve unrelated work and existing sessions.
- Read the current capture guide and use its working recipe. Inspect real frames and run frame_check; do not mistake black, stale or empty captures for gameplay.
- Keep audio as accepted by my listening pass unless a real regression requires a fix.

Use this coordination chat as a REQUIRED reviewer:
1. Before approving each lane’s scope and plan.
2. At the representative character/animation sample.
3. When evidence or camera reproduction needs clarification.
4. Before each merge.
5. Before declaring this polish pass complete.

Use the existing request-file/JSON-reply bridge. Supply exact candidate hashes and evidence paths. These are delegated coordination approvals, not claims that I personally approved every visual choice.

You may make routine reversible implementation decisions, coordinate workers, fix bugs and merge PRs under the established authorization: both required QA reviewers say SHIP, the exact integrated candidate passes the required bounded tests and boot checks, contract changes are listed, and the coordination chat explicitly approves the merge. Do not bypass failed checks or expand scope to avoid a blocker.

Keep genuinely reserved owner decisions—such as changing sprite sizes, a major visual-direction change, public release or spending money—separate. Continue independent work while such an item waits.

Follow the existing usage guard/checkpoint/resume protocol. Ensure headless workers are covered by the coordinator’s tested pause protocol. Resume only from a verified reset and checkpoint; never assume a worker completed because it stopped.

## Final acceptance pass

After integration, perform a normal keyboard-driven outing with the NPC routines running:
New Game → creation → first meeting → feeding → leash → exploration/discoveries → Emma/Cooper → Mrs. Wilson → return home → reflection → title → second New Game.

Also verify:
- camera stability at the recorded southern boundary;
- two nearby NPCs do not compete during a conversation;
- home and social actions visibly match their dialogue;
- relevant different outcomes produce truthful, meaningfully different reflections;
- pause, repeated interactions and scene changes leave no stuck input or duplicate rewards;
- fresh-clone import, full bounded suite, startup and macOS/Web export checks pass.

Use scripted fixtures for additional branch coverage, but clearly distinguish those from the normal-game playthrough. Record anything that cannot actually be verified.

Deliver one consolidated report with before/after visuals, playable build paths, checks performed, remaining issues and any owner decisions. “Done” means this first outing meets the agreed polish criteria; do not start more days, NPCs or features.

Begin by inspecting the current state and evidence, then send your proposed lane scopes and dependency order to the coordination chat. Do not wait for me to carry messages between lanes.
