---
type: epic
title: "Chords"
parent: initiative-voxharmony
covers: ["CAP-6"]
okrs: ["OKR-6"]
invariants: ["INV-4", "INV-6"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-your-voice-in-harmony", "epic-effects"]
refined: true
risk: high
---

# Chords

## Description

A singer sees chords for the melody alone, corrects them, or takes them from a recording that has chords in it. The harmony follows the chords.

## Outcome

A singer gets chords that fit the melody, with the songbook chord among three proposals on at least 60 % of beats.

## OKRs

| ID | Measure | Baseline | Passable | Good | Excellent | How Measured | Owning Stories |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OKR-6 | Useful chords: share of beats where the songbook chord is in one of the three proposals | not measured | 60 % | 75 % | 85 % | Core test on public-domain songs | S1, S2 |

## Invariants

- **INV-4 — One choice per note:** The harmony planner shall choose each harmony pitch once per sung note.
- **INV-6 — The singer decides:** The app shall let the singer replace every estimated key, tempo and chord.

## Requirements

- **E04-REQ-01 (OKR-6) — Auto Chords:** WHEN a take is analysed, the app shall propose three chord progressions for its melody, ranked by confidence.
- **E04-REQ-02 — Chord lane:** The chord lane shall show the chosen progression above the sung notes.
- **E04-REQ-03 — One chord:** WHEN the singer replaces a chord, the app shall keep that chord until the singer changes it.
- **E04-REQ-04 — Harmony follows:** WHEN the singer changes a chord, the planner shall plan the harmony again with that chord.
- **E04-REQ-05 — Fit the chord:** IF a scale-step harmony clashes with the chord under a held chord note, THEN the planner shall move that harmony to the next chord note.
- **E04-REQ-06 — Unsure:** IF the confidence of a chord is below 50 %, THEN its chip shall have a dotted outline.
- **E04-REQ-07 — Song:** WHEN the singer picks a song, the app shall read the chords and the beat of that song.
- **E04-REQ-12 — Chords in the take:** WHEN the take itself holds chords, such as a guitar or a piano, the app shall read the chords from the take.
- **E04-REQ-13 (OKR-6) — Chords on the beat:** WHEN the singer changes the tempo or the bars, the app shall read the chords of a recording or a song again, so that they change on those beats.
- **E04-REQ-08 — Line up:** WHEN the song contains the same vocal, the app shall align the song with the take to within 50 ms.
- **E04-REQ-09 — Nudge:** IF the alignment confidence is below 50 %, THEN the app shall offer a nudge control with both sounds playing.
- **E04-REQ-10 — Melody or Song:** WHEN the singer switches between Melody and Song, the app shall keep the edits of each.
- **E04-REQ-11 — Song stays out:** The app shall leave the song out of every mix and export.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer gets chords from the melody alone | E04-REQ-01, E04-REQ-02, E04-REQ-03, E04-REQ-04, E04-REQ-05, E04-REQ-06 | INV-4, INV-6 | OKR-6 |
| **S2** | A singer takes the chords from a recording that has them | E04-REQ-07, E04-REQ-08, E04-REQ-09, E04-REQ-10, E04-REQ-11, E04-REQ-12, E04-REQ-13 | INV-4, INV-6 | OKR-6 |

## Done when

- OKR-6 is at least passable on public-domain songs in core tests.
- Changing one chord changes the harmony under it and nothing else.
- A song with the same vocal lines up within 50 ms without help.
- Chosen chords survive a restart and a new analysis (INV-6).

## Boundaries

- Non-goal: jazz voicings; those are epic-styles.
- Non-goal: mixing the song into the result.
- Touch point: the chord lane in the take document — read by epic-styles; owner: epic-chords.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
