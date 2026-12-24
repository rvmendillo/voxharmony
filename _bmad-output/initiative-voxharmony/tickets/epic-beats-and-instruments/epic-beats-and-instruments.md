---
type: epic
title: "Beats and instruments"
parent: initiative-voxharmony
covers: ["CAP-12"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-8"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-multitrack"]
refined: true
risk: medium
---

# Beats and instruments

## Description

A singer adds drums from a step sequencer and instruments from a piano roll, or lets the app play a backing from the chords.

## Outcome

A singer turns a melody into a song with a beat, a bass and chords, without any other app.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.

## Requirements

- **E10-REQ-01 — Step sequencer:** The drum track shall hold patterns of sixteen steps for at least eight drum sounds.
- **E10-REQ-02 — Patterns:** The singer shall place up to four different patterns on the bars of a song.
- **E10-REQ-03 — Swing:** The Swing control shall delay every second step by up to a third of a step.
- **E10-REQ-04 — Free sounds:** The app shall play instruments from sounds whose licence allows it, and the build shall fetch them, so that none is in the repository.
- **E10-REQ-05 — Piano roll:** WHEN the singer adds, moves, stretches or removes a note in the piano roll, the app shall play the changed notes.
- **E10-REQ-06 — Instruments:** The app shall offer at least five instruments, among them keys, bass and a pad.
- **E10-REQ-07 — Backing from chords:** WHEN the singer picks a backing, the app shall play the chord lane with a bass and a chord instrument.
- **E10-REQ-08 — Backing follows:** WHEN a chord changes, the backing shall play the new chord.
- **E10-REQ-09 — Follow the tempo:** WHEN the tempo changes, the drum and instrument tracks shall keep their notes on the same beats.
- **E10-REQ-10 — Move a harmony note:** WHEN the singer drags a harmony note in the piano roll, the app shall sing that note at the new pitch.
- **E10-REQ-11 — MIDI in:** WHEN the singer imports a MIDI file, the app shall add an instrument track for each of its parts.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer adds a beat | E10-REQ-01, E10-REQ-02, E10-REQ-03, E10-REQ-04, E10-REQ-09 | INV-2, INV-5, INV-8 | – |
| **S2** | A singer adds instruments and a backing from the chords | E10-REQ-05, E10-REQ-06, E10-REQ-07, E10-REQ-08, E10-REQ-10, E10-REQ-11 | INV-2, INV-5, INV-8 | – |

## Done when

- The demo take gets a beat and a backing from its chords in three taps.
- Drums, bass and chords sit on the beat to within 1 ms in the export.
- A moved harmony note is sung at its new pitch and stays there after a restart.

## Boundaries

- Non-goal: recorded sample packs and loops of other makers.
- Non-goal: hosting instruments of other makers.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
