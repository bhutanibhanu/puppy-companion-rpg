# Project Handoff — Puppy Companion RPG

> Source of truth from the design team (received 2026-11-05). Do not edit; record
> deviations and assumptions in `docs/decision-log.md` instead.

## Your Role

You are the lead technical designer and developer for a new 2D indie RPG being developed as a university game development class project.

Your immediate responsibility is to establish the **technical foundation, architecture, visual direction, and initial playable prototype**.

We are simultaneously discussing and refining gameplay design in another conversation. Therefore, work independently on technical decisions where appropriate, but do not make major unapproved gameplay or narrative decisions.

**Your goal:** Build a clean, extensible foundation that can accommodate evolving gameplay requirements without significant rewrites.

---

## 1. Game Overview

**Working title:** Puppy Companion RPG (temporary)

**Genre:** 2D top-down, grid-based companion RPG with exploration, pet care, dialogue, and situational decision-making.

**Primary inspiration:** Classic 2D Pokémon games (FireRed/LeafGreen) for overworld movement, exploration, NPC interactions, and dialogue.

**Game premise:**

The player has just adopted a puppy. They arrive home, begin building a relationship, care for their puppy, and eventually explore their neighborhood.

During walks, they encounter other dog owners. Through conversations, observations, and decisions, the player determines whether and how their puppy should interact with other dogs.

The objective isn't simply to maximize social encounters. It's to raise a healthy, confident puppy while making thoughtful decisions about its well-being.

The game should feel cozy, charming, and accessible, but feature meaningful choices and consequences.

**Target MVP experience:** One complete first day, approximately 15–20 minutes of gameplay.

---

## 2. Confirmed Gameplay Decisions

### A. Player customization

Four base playable characters:

- Male character — light skin tone
- Male character — darker skin tone
- Female character — light skin tone
- Female character — darker skin tone

Allow player naming and basic appearance customization, such as clothing colors.

Use a consistent pixel-art style. Design the character system to support additional customization later.

### B. Puppy selection

Initial options:

- Three puppy breeds (suggested: Retriever, Corgi, Beagle)
- Two fur-color variations per breed
- Custom puppy name

Breed and fur color should not determine behavior, intelligence, safety, or personality.

For now, implement a data-driven selection system that can support additional breeds and cosmetic variations.

### C. Puppy personality

We've selected a hybrid personality system: **initial temperament + evolving behavior**.

Three initial temperaments:

1. Curious — more likely to investigate unfamiliar things.
2. Cautious — prefers observation and proximity to its owner.
3. Playful — more easily excited by toys and activity.

Temperament is assigned independently of breed and appearance and should not simply determine whether the player succeeds or fails.

Puppy behavior develops through experience.

Long-term development stats:

- Bond — relationship with the player.
- Confidence — comfort in unfamiliar situations.
- Social Comfort — comfort around other dogs.

Temporary states:

- Energy
- Stress
- Health (initially healthy/injured rather than a complex health simulation)

Create a flexible, centralized puppy state model. Exact starting values, balancing formulas, and progression rates are not finalized.

### D. World design

The world consists of two primary environments.

**Home interior:**

- Visually richer, warmer, and more detailed than the outdoor overworld.
- One main playable room initially.
- Furniture and interactive objects.
- Puppy food bowl, toy basket, bed, and front door.
- Small animations and environmental details.

**Neighborhood:**

- Classic Pokémon-inspired top-down 2D RPG.
- Grid/tile-based movement.
- Sidewalks, roads, houses, trees, park, and NPCs.
- Puppy follows the player.
- Collision detection and NPC interaction zones.
- Initially use a carefully designed map, not procedural world generation.

Use modular map/scene architecture so more environments can be added later.

### E. Basic gameplay systems

MVP systems:

- Player movement and collision
- Puppy following
- Puppy idle and behavioral states
- Interactable objects
- Scene transitions
- NPC dialogue
- Branching conversation support
- Puppy stat management
- Simple feeding and play interactions
- Persistent state during the first day's playthrough

Later possibilities, not required now:

- Multi-day progression
- Complex hunger or hygiene systems
- Potty training
- Procedural neighborhoods
- NPC relationship progression
- More elaborate pet-care simulation

---

## 3. Opening Sequence — Confirmed Direction

1. **Main Menu** — New Game, Continue (when supported), Settings, Quit.
2. **Character Creation** — Choose player appearance and name.
3. **Puppy Selection** — Choose breed, fur color, and name.
4. **Arrival at Home** — Player and recently adopted puppy enter their new home. Short introduction, then the player gains movement control quickly.
5. **First Puppy Interaction** — Approach the puppy and interact. Possible actions: kneel down and offer a hand; call the puppy over; give the puppy space. Different temperaments can produce slightly different reactions.
6. **Home Exploration** — Interact with food bowl, toy basket, puppy bed, and other objects. Feeding is a required introductory activity. Play and rest can be optional.
7. **Prepare for Walk** — Interact with the leash near the front door. Leave home and transition into the outdoor tile-based neighborhood.
8. **Neighborhood Exploration** — Player walks, puppy follows, and NPCs can be approached. Later, three separate dog-owner encounters will form the main decision-making gameplay.
9. **Return Home** — The first day ends with the puppy reacting to the day's experiences.

We will design the specific encounters and endings separately.

---

## 4. Interaction Architecture

Build an extensible interaction framework rather than hardcoding each encounter.

It should eventually support:

- Player approaching an NPC.
- NPCs initiating interactions.
- Dialogue boxes.
- Multiple dialogue options.
- Asking optional questions before committing to decisions.
- Observing dogs and environmental clues.
- Dialogue conditions based on puppy state.
- Consequences modifying puppy stats.
- NPC memory and encounter flags.
- Returning to exploration after an interaction.

**Important:** We have not decided whether final conversations will be entirely handcrafted or incorporate AI-driven NPC dialogue.

For the initial prototype, use structured, handcrafted placeholder dialogue in a data-driven format. Do not integrate an LLM or external AI API yet.

Keep dialogue presentation separate from dialogue logic so we can later support focused encounter views, character portraits, and more dynamic conversations.

---

## 5. Puppy Behavior Architecture

Design the puppy as an autonomous companion with simple behavior states:

- Following player
- Idle
- Investigating
- Observing
- Playing
- Resting
- Seeking safety

Initially implement only the states necessary for the playable foundation, especially Follow and Idle, with one or two simple context reactions.

Other behaviors can be introduced incrementally.

Avoid implementing a complicated AI system. A finite-state machine or similar lightweight architecture should be sufficient.

The player's decisions must eventually affect the puppy's future behavior, but complex learning or advanced simulation is unnecessary.

---

## 6. Immediate Technical Tasks

- **Task A — Engine:** Compare Godot 4, Phaser + TypeScript, Unity 2D (2D pixel-art suitability, grid movement and tilemaps, scene management, dialogue, animation workflows, iteration speed, student-project complexity, export/distribution, maintainability). Current preference: Godot 4 unless there is a strong reason otherwise. Select and briefly document reasoning.
- **Task B — Architecture:** Project structure and major modules (game manager, player controller, puppy controller, puppy state/stat system, character customization data, scene/level manager, interaction system, dialogue manager, NPC controller, UI manager, save/load manager). Adjust per engine. Avoid overengineering.
- **Task C — Visual standards:** Art resolution, tile size (16×16 or 32×32), character sprite dimensions, puppy sprite dimensions, camera behavior, screen resolution and scaling, pixel-art import/filtering, animation conventions, dialogue UI styling. Cozy, charming, readable, classic RPG. Home more detailed than neighborhood but consistent. Placeholder art first.
- **Task D — First prototype (graybox):** (1) four-direction controllable character; (2) small tile-based environment; (3) collision; (4) puppy following the player; (5) interactive object on E; (6) dialogue box that opens, advances, closes; (7) transition between house and outdoor scenes.
- **Task E — Data models:** Four player presets, appearance variations, puppy breeds and colors, temperaments, puppy stats. Data-driven so new content needs no gameplay-logic rewrite.

## 7. Design Principles

- **A. MVP first.** Class project; avoid a large simulation.
- **B. Keep core systems modular.**
- **C. Avoid feature creep.** No combat, inventory, crafting, multiplayer, or unrelated RPG systems.
- **D. Don't overbuild pet care.** Feeding and play are lightweight interactions.
- **E. Dog interactions are the eventual central mechanic.** Player learns to evaluate situations, not pick the right quiz answer. Don't punish declining unsafe interactions.
- **F. Personality visible through behavior,** not only meters.
- **G. Keep decisions documented.** Separate confirmed requirements from implementation assumptions.

## 8. Scope Boundaries

**May decide independently:** engine and version, architecture, scene structure, coding conventions, movement and camera, tile size and coordinates, placeholder assets, basic UI foundation, file organization, data formats, testing/debugging strategies.

**Do not finalize without gameplay input:** NPC personalities and dialogue, whether AI-generated NPC conversations are used, stat progression formulas, injury mechanics, win/loss conditions, endings, full encounter mechanics, long-term progression, care mechanics beyond basic MVP.

Make reversible assumptions and document them.

## 9. Deliverables

1. Technical Design Document
2. Visual Direction Document
3. MVP Implementation Plan
4. Initial Project Scaffold
5. First Playable Prototype
6. Lightweight decision log (confirmed requirements, technical decisions, assumptions, unresolved questions)

## 10. Reporting

At the end of initial work, report: what was implemented; technical choices and why; how to run/test; functional vs placeholder; gameplay decisions needed next.
