---
type: epic
title: "Styles"
parent: initiative-voxharmony
covers: ["CAP-3", "CAP-7"]
okrs: []
invariants: ["INV-1", "INV-4", "INV-7"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-chords"]
refined: true
risk: medium
---

# Styles

## Description

A singer chooses among thirteen styles, four of them learned from the owner's samples and three for whole a cappella groups, and can add improvised lines and a beatbox.

## Outcome

A singer picks a sound, from close acapella chords to improvised jazz, and it follows key and chords.

## Invariants

- **INV-1 — Own voice:** The app shall build every harmony voice from the singer's own take.
- **INV-4 — One choice per note:** The harmony planner shall choose each harmony pitch once per sung note.
- **INV-7 — Signature rule:** The harmony planner shall answer mi–re–do with sol–fa–mi above and do–la–sol below in every major key.

## Requirements

- **E05-REQ-01 — Acapella Triad:** WHILE Acapella Triad plays, its two voices shall complete a close three-note chord under the lead.
- **E05-REQ-02 — Choir Stack:** WHILE Choir Stack plays, its voices shall build a second-inversion chord with octave doubles.
- **E05-REQ-03 — Open Tides:** WHILE Open Tides plays, its voices shall sing more fourths and fifths than thirds.
- **E05-REQ-04 — Pentatonic Parallel:** WHILE Pentatonic Parallel plays, neighbouring voices shall stay two pentatonic steps apart.
- **E05-REQ-05 — Learned pattern:** WHEN a sample style sings the test melodies, its interval shares shall lie within 15 points of its sample.
- **E05-REQ-06 — Wide Halo:** The app shall offer Wide Halo with its 0.3.0 voices, levels and pans.
- **E05-REQ-07 — Jazz Color:** WHILE Jazz Color plays, its voices shall sing thirds, sevenths or ninths of the chord in use.
- **E05-REQ-08 — Pop + Jazz:** The app shall offer Pop + Jazz with a scale third above and jazz notes around the lead.
- **E05-REQ-09 — Improvised line:** WHEN a sung note lasts at least one beat, the improvised voice shall move through chord and scale notes.
- **E05-REQ-10 — In key:** The improvised voice shall start and end every run on a chord note.
- **E05-REQ-11 — Re-roll:** WHEN the singer taps Re-roll, the app shall replace the improvised line with a new one.
- **E05-REQ-12 — Bass:** WHILE a style with a bass plays, the bass shall sing the root of the chord at least eight semitones below the lead.
- **E05-REQ-13 — Whole group:** WHILE Full Acapella plays, its four voices and the lead shall sing every note of the chord.
- **E05-REQ-14 — Humming:** WHILE Humming Choir plays, its voices shall sing without consonants.
- **E05-REQ-15 — Beatbox:** WHERE the singer turns the beatbox on, the app shall place its hits on the beats in use.
- **E05-REQ-16 — No beat:** IF no steady beat was heard, THEN the beatbox shall follow the best guess and the app shall offer to set a tempo.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer uses the styles learned from the samples | E05-REQ-01, E05-REQ-02, E05-REQ-03, E05-REQ-04, E05-REQ-05, E05-REQ-06 | INV-1, INV-4, INV-7 | – |
| **S2** | A singer adds jazz colour and improvised lines | E05-REQ-07, E05-REQ-08, E05-REQ-09, E05-REQ-10, E05-REQ-11 | INV-1, INV-4, INV-7 | – |
| **S3** | A singer fronts a whole a cappella group | E05-REQ-12, E05-REQ-13, E05-REQ-14, E05-REQ-15, E05-REQ-16 | INV-1, INV-4, INV-7 | – |

## Done when

- Thirteen styles play on the demo take.
- Each sample style matches the interval pattern measured in its sample, to within 15 points.
- No improvised run leaves the key except for one approach note at most, and every run lands on a chord note.
- Re-roll gives a different line, and the same seed gives the same line.

## Boundaries

- Non-goal: learning a style from a file inside the app.
- Non-goal: storing the samples; only their measured shares are kept (INV-9).

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
