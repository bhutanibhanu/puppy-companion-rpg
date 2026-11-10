# ADR-0000: Record architecture decisions
- **Status:** Accepted
- **Date:** 2026-11-05
- **Deciders:** Ray (owner), Claude (dev)
- **Related:** ADR-0001, ADR-0002, ADR-0003, ADR-0004, docs/DECISIONS.md (D-010)
## Context
The project is a solo student build with several parallel Claude lane chats that start
fresh with no memory of earlier sessions. Each lane needs to know why the spine looks the way
it does, or it will "fix" a deliberate choice, such as the runtime-built TileSet or the
missing `class_name`.

Spec 01 §7G and §9 ask for documented decisions that keep confirmed requirements apart from
implementation assumptions. The owner also syncs a separate design conversation through four
docs on GitHub `main` (D-010). `docs/DECISIONS.md` is the running log there: one table row per
technical decision, deviation, or assumption, with a status.

A table row has no room for the alternatives and trade-offs behind the few decisions that
shape everything else (engine, movement model, data format, team workflow).
## Decision
We chose to record the major architectural decisions as numbered ADRs in `docs/adr/`, using
Michael Nygard's format (context, decision, alternatives, consequences). ADRs are append-only:
a changed decision gets a new ADR that supersedes the old one, which is then marked
superseded. `DECISIONS.md` stays the complete running log. An ADR expands one or more of its
entries (cited by D-id), and each entry keeps its one-line rationale.
## Alternatives considered
- **DECISIONS.md only** — rejected because table cells can't hold rejected options and
  consequences, so a later lane could not tell a deliberate trade-off from an accident.
- **A single long design doc with a decisions chapter** — rejected because it gets edited in
  place, which loses the history of what was believed when. It also merges badly across
  parallel lanes.
- **ADRs for every decision** — rejected because most decisions (lock reasons, door
  triggers) are small and well served by a table row. Hundreds of ADRs would bury the four
  that matter.
## Consequences
**Positive:**
- A fresh lane chat can read four short files to learn the load-bearing choices and what was
  rejected.
- Append-only records keep the reasoning at the time of each decision.

**Negative / costs:**
- Two places to update when a big decision changes: the DECISIONS row and a superseding ADR.
- Someone has to judge what counts as "architectural".

**Neutral / things to watch:**
- Rule of thumb: write an ADR when a decision constrains more than one lane or would be
  costly to reverse. Otherwise a DECISIONS row is enough.
- Foundation ADRs are written on `feat/foundation`. Their DECISIONS rows stay `planned`
  until the owner merges to `main`.
## References
- Michael Nygard, "Documenting Architecture Decisions" (2011)
- docs/DECISIONS.md, CLAUDE.md "Sync docs"
- docs/specs/01-technical-handoff.md §7G, §9
- docs/features/foundation/design.md §5 ("ADRs to write")
