---
id: 2
type: story
title: "A singer adds instruments and a backing from the chords"
parent: epic-beats-and-instruments
covers: ["E10-REQ-05", "E10-REQ-06", "E10-REQ-07", "E10-REQ-08", "E10-REQ-10", "E10-REQ-11"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-8"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer adds instruments and a backing from the chords

## Description

A piano roll for instrument tracks and harmony notes, five instruments, and a backing that follows the chord lane.

## Requirements

- **E10-REQ-05 — Piano roll:** WHEN the singer adds, moves, stretches or removes a note in the piano roll, the app shall play the changed notes.
- **E10-REQ-06 — Instruments:** The app shall offer at least five instruments, among them keys, bass and a pad.
- **E10-REQ-07 — Backing from chords:** WHEN the singer picks a backing, the app shall play the chord lane with a bass and a chord instrument.
- **E10-REQ-08 — Backing follows:** WHEN a chord changes, the backing shall play the new chord.
- **E10-REQ-10 — Move a harmony note:** WHEN the singer drags a harmony note in the piano roll, the app shall sing that note at the new pitch.
- **E10-REQ-11 — MIDI in:** WHEN the singer imports a MIDI file, the app shall add an instrument track for each of its parts.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-5` (heard is exported), `INV-8` (no clipping)
- Must not change: Harmony notes that the singer has not touched.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E10-REQ-05 | Add, move, stretch and remove notes | The rendered track follows | Core test and UI test |
| E10-REQ-06 | C4 on each instrument | 261.6 Hz within 5 cents | Core test |
| E10-REQ-07, E10-REQ-08 | C, Am, F, G; then G to Em | Bass roots and chord notes follow | Core test |
| E10-REQ-10 | Move one harmony note up a tone | Only that note changes, sung by the shifter | Core test |
| E10-REQ-11 | A type 1 MIDI file with three parts | Three tracks with the right notes | Core test |

Verify: Pick a backing for the demo take, change one chord and play: bass and chords change there.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-beats-and-instruments/epic-beats-and-instruments.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#timeline
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-4, AD-11, AD-16)
