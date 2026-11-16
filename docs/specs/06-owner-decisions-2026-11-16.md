# Puppy Companion RPG: Owner Decisions, First Outing (2026-11-16)

> Source of truth from the project owner. Approved in the planning chat: §1–§3 on 2026-11-11,
> §4 on 2026-11-16, when the owner asked for this record to be saved. Extends and, where it says
> so explicitly, amends `01-technical-handoff.md`, `02-encounter-spec-v1.md`,
> `03-npc-memory-routines.md` and `04-owner-decisions-2026-11-09.md`. Do not edit. Record
> deviations in `docs/DECISIONS.md` and open points in `docs/OPEN_QUESTIONS.md`. Summarized in
> `docs/GAME_DESIGN.md`. The implementation plan built on it is `docs/mvp-plan.md`.
>
> Only approved decisions are recorded here. Decisions still pending (house framing, the
> fallback cut order, and others) are listed in `docs/mvp-plan.md` §0 and are **not** part of
> this spec until the owner approves them. Spec number 05 is reserved for the art-direction spec.

## 1. Confirmed product direction (2026-11-11, owner's words)

We are building the puppy's first outing as a complete, enjoyable and presentable game
experience. Approximately ten minutes is acceptable. The current version ends after returning
home and reflecting on the walk. It should establish how future outings could develop the
puppy and its relationships.

The playable experience should follow this arc:

1. **Prepare at home.** A short, natural introduction establishes that I have just adopted this
   puppy. Character and puppy selection, the first interaction, feeding and collecting the
   leash lead into the first walk. Let me see the puppy's personality through its responses.
2. **Explore the neighborhood.** Give the walk a simple purpose, such as visiting the park. The
   neighborhood should feel inviting and offer several small interactions along a readable
   route. Use environmental discoveries, a brief neighbor interaction and puppy reactions to
   give the walk variety.
3. **Experience the main encounter.** Emma & Cooper provide the substantial interactive
   situation. Include natural conversation, optional questions, observation, movement,
   approaching gradually, responding to excitement, stepping back and ending the interaction.
   The puppy's responses should make the consequences understandable.
4. **Return home.** Let me choose when to finish the outing. The puppy's behavior at home
   should reflect its current condition and the experiences we shared.
5. **Reflect and see progress.** Give concise, specific feedback connecting: what I did; how
   the puppy responded; what changed or became familiar; something I could try on a future
   outing. For example, the game might acknowledge that I gave the puppy time to observe,
   noticed its discomfort and increased the distance. Peaceful observation and choosing to
   leave should support a satisfying outcome. Show consequences when I push too far, with an
   opportunity to recover.

The ending should leave me understanding the experience and wanting another walk. This build
ends there.

**Quality priorities**

- An attractive, cohesive home and neighborhood.
- Readable, expressive puppy artwork and consistent human characters.
- Comfortable movement, stable camera behavior and legible UI.
- Handcrafted dialogue with personality, clear choices and appropriate follow-up.
- A few convincing reactions and a satisfying homecoming.
- A modest free audio package, with practical volume control, scoped into the plan.

**Stats.** Use Bond, Confidence, Social Comfort, Energy and Stress where they meaningfully
support this outing. Keep numerical tuning provisional. Explain their implemented effects
through behavior, observations and reflection. Scope additional behavior work to the moments
this experience needs.

**Preserve** the approved customization, breed silhouettes, free-asset requirements and sprite
contracts. The art chat is finalizing the asset package separately.

**Owner's manual feedback (to be addressed):**

- Improve the house's fullscreen framing and surrounding gray area.
- Slow Emma's walking to a comfortable pace.
- Keep the current notice distance.
- Verify and explain the greeting cooldown.
- Reproduce and fix the outdoor shaking near the southern map boundary, observed while moving
  down as Emma exited the park gate.

**Success** means someone can play the entire first outing, enjoy being with the puppy,
understand the effects of their choices and reach a satisfying ending. Measure the natural
playtime once the complete outing exists.

### Amendments to earlier specs (explicit)

- **Length:** the December build is one first outing of about ten minutes. This replaces the
  "about 15–20 minutes" MVP target (01 §1) for this build.
- **Encounters:** Emma & Cooper is the one main encounter of this build, with a brief neighbor
  interaction and environmental discoveries for variety. This replaces "three dog-owner
  encounters" (01 §3 step 8) for this build. The other encounters are future work.
- **Ending:** the build ends after returning home and the reflection (01 §3 step 9, OQ-G4).

## 2. Planning decisions (2026-11-11)

1. **Slice A** is the complete Emma & Cooper encounter. Before parallel encounter and npc-m2
   work begins, their small shared interface is identified, including who owns Cooper's
   temporary placement and his eventual routine integration. Dates are targets.
2. **QA:** one initial QA review for ordinary feature work, followed by targeted verification
   of fixes. Broader review when a fix affects shared behavior. State corruption, duplicate
   rewards and broken import/build paths are blockers. Testing is scaled to the change.
3. **Saving:** keep memory serialization coverage. Any lack of player-facing saving is described
   as an explicit December scope reduction against spec 03, without unmeasured estimates. (The
   reduction itself is pending: `docs/mvp-plan.md` §0.)
4. **Leash:** `day1.has_leash` keeps meaning "collected". Any attached/leashed state is separate
   state with a defined owner. (The attachment design is pending: `docs/mvp-plan.md` §0.)
5. **NPC memory:** variant priority is built around the latest meaningful outcome and
   unresolved concerns, and a later positive experience can supersede an earlier stressful one.
   Unreached relationship categories stay reserved, with no multi-day implementation.
6. **End of day:** the puppy's current needs take priority, and encounter history informs the
   wording. Keep a confirmation before ending the day, and keep the quiet-day outcome.
7. **Builds:** an early runnable export checkpoint after Slice A, and another after real art
   imports. The southern camera shake, Emma's excessive speed and the greeting-timing
   investigation are in the follow-up plan.
8. **Art approvals:** any sprite-size change, and any release with placeholder art, need the
   owner's approval.
9. **Playtime:** measure it once the complete outing exists. Don't lengthen the opening just to
   meet an estimated duration.
10. **Spec numbering:** coordinated with the planned art-direction spec so both documents get
    unique names.

## 3. Gameplay guidance (2026-11-11, owner proposals consolidated into §1)

Where this section and §1 differ, §1 wins.

- **Motivation:** the player helps their newly adopted puppy become a companion who can
  comfortably share more experiences with them. Socialization supports that through
  familiarity, confidence and opportunities to do things together. Temperament gives each
  playthrough a different personality. Long-term motivation is unlocking neighborhood
  activities and places together, supported by relationships with familiar people and dogs.
  **Specific unlock systems stay future proposals** until their scope is approved.
- **Prologue:** quickly give the player a puppy, a relationship to develop and a concrete first
  goal. The first interaction reveals temperament through visible behavior. Feeding and
  preparing the leash introduce care through actions. The first outing has a simple purpose.
  An unfamiliar situation introduces observation, distance and responding to the puppy.
  Returning home shows what changed. Present the outing goal through existing dialogue and
  interactions. Keep the opening short.
- **Loop:** choose an outing intention → explore → observe cues → decide what to try → adjust
  distance or activity → see the puppy respond → gain progress → reflect at home. The encounter
  lets the player form a plan and revise it: Q gives useful observations, movement changes the
  situation, and contextual actions give ways to respond.
- **Slice A playtest questions:** do players understand what they are trying to accomplish;
  notice and interpret the dogs' behavior; understand how their actions change the situation;
  feel a reason to try another approach or experience?
- **Stat roles:** Bond = trust and cooperation with the player. Confidence = comfort exploring
  unfamiliar situations. Social Comfort = comfort around other dogs. Energy = capacity for
  activity and need for rest. Stress = immediate behavior and the need for space or
  reassurance. For every implemented effect, explain what the player can see or do
  differently. Thresholds and balancing stay provisional. Temperament stays an independent
  source of behavior.
- **Rewards, three layers:** (1) immediate visible responses; (2) persistent progress from
  meaningful experiences (small stat changes, familiarity with particular people or dogs);
  (3) recognition later (changed behavior, remembered dialogue, the homecoming reaction). Calm
  observation, appropriate intervention and respectful disengagement support progress.
  Overcommitting can produce stress or fatigue and a chance to recover. A completed encounter
  awards its consequences once. Cosmetic rewards, unlockable activities and additional routes
  are separately scoped future proposals.

## 4. Documentation and coordination (2026-11-16)

1. `docs/mvp-plan.md` is the **authoritative implementation plan**: goal, approved scope,
   player experience, implementation order, dependencies and quality expectations.
2. `CLAUDE.md` carries the short goal and the required-reading links near the top, so every
   chat and lane finds the plan.
3. **Precedence:** newer approved specs supersede older requirements only where they explicitly
   amend them. An art specification governs art and does not automatically override unrelated
   gameplay requirements.
4. **Phase boundaries:** each lane checks `origin/main` for relevant updates and rereads changed
   planning documents. It synchronizes its worktree when integration or relevant changes
   require it, then runs the appropriate checks. Material scope or contract conflicts are
   escalated to the owner.
5. Every lane records **the plan commit it read and the acceptance checks its work serves**.
6. Pending decisions stay visibly pending until the owner settles them.
