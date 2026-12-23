---
id: 1
type: story
title: "A singer reads the arrangement as a score"
parent: epic-score-and-exchange
covers: ["E08-REQ-01", "E08-REQ-02", "E08-REQ-03", "E08-REQ-04", "E08-REQ-05"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["10.2"]
refined: true
hitl: false
risk: medium
---

# A singer reads the arrangement as a score

## Description

The Studio shows lead and harmonies as staves with chord symbols and solfège, follows the music and shares a PDF.

## Requirements

- **E08-REQ-01 — Staves:** The score shall show the lead and every harmony voice on its own staff with clef, key and metre.
- **E08-REQ-02 — Note values:** The score shall round the sung notes to the beat, down to sixteenths.
- **E08-REQ-03 — Chords and syllables:** The score shall print chord symbols above the lead with solfège syllables below each staff.
- **E08-REQ-04 — Follow:** WHILE the song plays, the score shall mark the bar that sounds.
- **E08-REQ-05 — PDF:** WHEN the singer shares the score, the app shall write it as a PDF file.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-5` (heard is exported), `INV-10` (original kept)
- Must not change: The note view.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E08-REQ-01, E08-REQ-02 | The public-domain songs, sung with human timing | The written pitches, values, rests and ties | Core test |
| E08-REQ-03 | The demo take with chords | Symbols and syllables at their notes | Core test and screenshot |
| E08-REQ-04 | Play the demo take | The marked bar moves | UI test |
| E08-REQ-05 | Share the score | A PDF whose text holds title and chords | App test |

Verify: Compare the score of the demo take with the printed song: pitches, note values, bars and chords agree.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-score-and-exchange/epic-score-and-exchange.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#score
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-11, AD-14)
