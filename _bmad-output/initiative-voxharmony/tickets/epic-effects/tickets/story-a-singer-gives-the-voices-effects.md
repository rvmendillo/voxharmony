---
id: 2
type: story
title: "A singer gives the voices effects"
parent: epic-effects
covers: ["E07-REQ-07", "E07-REQ-08", "E07-REQ-09", "E07-REQ-10", "E07-REQ-11"]
okrs: []
invariants: ["INV-1", "INV-5", "INV-8", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer gives the voices effects

## Description

Presets such as a studio room, a great hall, an old radio or a robot colour the lead and the harmonies, live and in every export.

## Requirements

- **E07-REQ-07 — Effect presets:** The app shall offer at least ten effect presets for the lead and for the harmony voices.
- **E07-REQ-08 — Amount and size:** WHILE the take plays, the app shall apply changes of effect amount or room size within 100 ms.
- **E07-REQ-09 — Voice types:** WHEN the singer picks a deeper or brighter voice type, the app shall move the formants without moving the notes.
- **E07-REQ-10 — Off means off:** WHILE every effect is off, the mixer shall pass the voices unchanged.
- **E07-REQ-11 — No clicks:** WHEN the singer changes an effect during playback, the mixer shall cross over within 50 ms.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-5` (heard is exported), `INV-8` (no clipping), `INV-10` (original kept)
- Must not change: The sound of takes without effects.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E07-REQ-07 | Every preset on a sung phrase | A changed sound, a level within 6 dB of the plain one, no clipping | Core test |
| E07-REQ-08 | Move the amount while blocks are pulled | The change is in the next block | Core test |
| E07-REQ-09 | Deep and bright voice types | Formants moved by the chosen share, notes within 10 cents | Core test; Praat |
| E07-REQ-10 | All effects off | Equal samples | Core test |
| E07-REQ-11 | Switch presets on a steady tone | No step larger than the tone itself makes | Core test |

Verify: Play the demo take and step through all presets: each one is audible in the rendered file, and none clips.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-effects/epic-effects.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-5, AD-6, AD-12)
