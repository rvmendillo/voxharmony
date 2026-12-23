---
id: 1
type: story
title: "A singer uses the styles learned from the samples"
parent: epic-styles
covers: ["E05-REQ-01", "E05-REQ-02", "E05-REQ-03", "E05-REQ-04", "E05-REQ-05", "E05-REQ-06"]
okrs: []
invariants: ["INV-1", "INV-4", "INV-7"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["4.2"]
refined: true
hitl: false
risk: medium
---

# A singer uses the styles learned from the samples

## Description

Acapella Triad, Choir Stack, Open Tides, Pentatonic Parallel and Wide Halo join the style list and follow the chords.

## Requirements

- **E05-REQ-01 — Acapella Triad:** WHILE Acapella Triad plays, its two voices shall complete a close three-note chord under the lead.
- **E05-REQ-02 — Choir Stack:** WHILE Choir Stack plays, its voices shall build a second-inversion chord with octave doubles.
- **E05-REQ-03 — Open Tides:** WHILE Open Tides plays, its voices shall sing more fourths and fifths than thirds.
- **E05-REQ-04 — Pentatonic Parallel:** WHILE Pentatonic Parallel plays, neighbouring voices shall stay two pentatonic steps apart.
- **E05-REQ-05 — Learned pattern:** WHEN a sample style sings the test melodies, its interval shares shall lie within 15 points of its sample.
- **E05-REQ-06 — Wide Halo:** The app shall offer Wide Halo with its 0.3.0 voices, levels and pans.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-4` (one choice per note), `INV-7` (signature rule)
- Must not change: The three styles from epic-your-voice-in-harmony.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E05-REQ-01 | Test melodies with chords | Lead and voices are three different chord notes within an octave on chord notes | Core test |
| E05-REQ-02 | The same | Gaps of a fourth then a third, and an octave double | Core test |
| E05-REQ-03 | The same | Fourths and fifths outnumber thirds | Core test |
| E05-REQ-04 | Pentatonic melodies | Two pentatonic steps between neighbours on at least 90 % of notes | Core test |
| E05-REQ-05 | The measured shares | Each share within 15 points | Core test with a table of numbers |
| E05-REQ-06 | The style list | Four voices with the 0.3.0 levels and pans | Core test |

Verify: Render the demo take in each style: the interval table printed by voxcli matches the measured table.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-styles/epic-styles.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-4, AD-8)
