---
id: 1
type: story
title: "A singer adds a beat"
parent: epic-beats-and-instruments
covers: ["E10-REQ-01", "E10-REQ-02", "E10-REQ-03", "E10-REQ-04", "E10-REQ-09"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-8"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["9.2"]
refined: true
hitl: false
risk: medium
---

# A singer adds a beat

## Description

A drum track with a step sequencer, four patterns, swing and drum sounds that the app makes itself.

## Requirements

- **E10-REQ-01 — Step sequencer:** The drum track shall hold patterns of sixteen steps for at least eight drum sounds.
- **E10-REQ-02 — Patterns:** The singer shall place up to four different patterns on the bars of a song.
- **E10-REQ-03 — Swing:** The Swing control shall delay every second step by up to a third of a step.
- **E10-REQ-04 — Free sounds:** The app shall play instruments from sounds whose licence allows it, and the build shall fetch them, so that none is in the repository.
- **E10-REQ-09 — Follow the tempo:** WHEN the tempo changes, the drum and instrument tracks shall keep their notes on the same beats.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-5` (heard is exported), `INV-8` (no clipping)
- Must not change: Tracks with recorded sound.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E10-REQ-01, E10-REQ-02 | Patterns A and B on alternate bars | Hits at the right times | Core test |
| E10-REQ-03 | Swing at 0 and at full | Second steps on time, then a third of a step late | Core test |
| E10-REQ-04 | Every drum and instrument | A sound with the expected pitch or noise | Core test with the sound bank |
| E10-REQ-09 | 120 to 90 beats per minute | Hits stay on their beats | Core test |

Verify: Program a kick on every beat at 120: the export has a kick every 0.5 s, to within 1 ms.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-beats-and-instruments/epic-beats-and-instruments.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#timeline
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-11, AD-16)
