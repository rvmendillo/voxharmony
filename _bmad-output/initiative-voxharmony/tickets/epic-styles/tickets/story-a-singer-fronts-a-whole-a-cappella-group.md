---
id: 3
type: story
title: "A singer fronts a whole a cappella group"
parent: epic-styles
covers: ["E05-REQ-12", "E05-REQ-13", "E05-REQ-14", "E05-REQ-15", "E05-REQ-16"]
okrs: []
invariants: ["INV-1", "INV-4", "INV-7"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [2]
refined: true
hitl: false
risk: medium
---

# A singer fronts a whole a cappella group

## Description

Full Acapella, Barbershop and Humming Choir bring a bass and up to four voices, and a beatbox can join every style.

## Requirements

- **E05-REQ-12 — Bass:** WHILE a style with a bass plays, the bass shall sing the root of the chord at least eight semitones below the lead.
- **E05-REQ-13 — Whole group:** WHILE Full Acapella plays, its four voices and the lead shall sing every note of the chord.
- **E05-REQ-14 — Humming:** WHILE Humming Choir plays, its voices shall sing without consonants.
- **E05-REQ-15 — Beatbox:** WHERE the singer turns the beatbox on, the app shall place its hits on the beats in use.
- **E05-REQ-16 — No beat:** IF no steady beat was heard, THEN the beatbox shall follow the best guess and the app shall offer to set a tempo.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-4` (one choice per note), `INV-7` (signature rule)
- Must not change: The notes of every other style.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E05-REQ-12 | Test songs with chords | The root on held notes, eight semitones or more below the lead, and nobody below it | Core test |
| E05-REQ-13 | Every chord of the key, with the lead on each of its notes | All notes of the chord sound | Core test |
| E05-REQ-14 | A word with an s | The s is below a tenth of its level in a sung voice | Core test |
| E05-REQ-15 | Beats that breathe, in bars of two to seven | Every hit lies on the beats | Core test and app test |
| E05-REQ-16 | A take without a steady beat | The hits follow the unsure beats, and a button opens the tempo | Core test |

Verify: Choose Full Acapella and a beatbox on the demo take: bass, chords and beat play together, each with a strip of its own.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-styles/epic-styles.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-4, AD-8)
