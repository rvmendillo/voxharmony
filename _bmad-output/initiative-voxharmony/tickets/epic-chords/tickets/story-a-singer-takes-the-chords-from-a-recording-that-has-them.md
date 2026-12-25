---
id: 2
type: story
title: "A singer takes the chords from a recording that has them"
parent: epic-chords
covers: ["E04-REQ-07", "E04-REQ-08", "E04-REQ-09", "E04-REQ-10", "E04-REQ-11", "E04-REQ-12", "E04-REQ-13"]
okrs: ["OKR-6"]
invariants: ["INV-4", "INV-6"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer takes the chords from a recording that has them

## Description

The app reads chords from sound: from an imported song, lined up with the take, or from a take sung with a guitar or a piano.

## Requirements

- **E04-REQ-07 — Song:** WHEN the singer picks a song, the app shall read the chords and the beat of that song.
- **E04-REQ-12 — Chords in the take:** WHEN the take itself holds chords, such as a guitar or a piano, the app shall read the chords from the take.
- **E04-REQ-13 (OKR-6) — Chords on the beat:** WHEN the singer changes the tempo or the bars, the app shall read the chords of a recording or a song again, so that they change on those beats.
- **E04-REQ-08 — Line up:** WHEN the song contains the same vocal, the app shall align the song with the take to within 50 ms.
- **E04-REQ-09 — Nudge:** IF the alignment confidence is below 50 %, THEN the app shall offer a nudge control with both sounds playing.
- **E04-REQ-10 — Melody or Song:** WHEN the singer switches between Melody and Song, the app shall keep the edits of each.
- **E04-REQ-11 — Song stays out:** The app shall leave the song out of every mix and export.

## Invariants & Boundaries

- Binding invariants: `INV-4` (one choice per note), `INV-6` (the singer decides)
- Must not change: The progressions and edits made from the melody.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E04-REQ-07 | Synthetic songs with known chords | The right chord on at least 85 % of beats | Core test |
| E04-REQ-08 | The vocal inside a song, 0 to 20 s later, with drums and chords | Offset within 50 ms | Core test |
| E04-REQ-09 | A song without the vocal | Nudge control shown | Core test and app test |
| E04-REQ-10 | Edit both, switch back and forth | Both edits kept | Core test |
| E04-REQ-11 | Export with a song chosen | The song is not in the file | App test |
| E04-REQ-12 | A synthetic voice over synthetic guitar chords | The right chord on at least 80 % of beats, and the melody still found | Core test |
| E04-REQ-13 | A guitar at 120, then a tempo of 71 in 3/4 | Every chord begins on a beat of the tempo in use | Core test; measured on 228 real recordings |

Verify: Import a synthetic song that contains the demo vocal 2.5 seconds later: the chords land on the right notes.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-chords/epic-chords.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#key-flows
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-7)
