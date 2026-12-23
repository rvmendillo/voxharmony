---
id: 1
type: story
title: "A singer gets chords from the melody alone"
parent: epic-chords
covers: ["E04-REQ-01", "E04-REQ-02", "E04-REQ-03", "E04-REQ-04", "E04-REQ-05", "E04-REQ-06"]
okrs: ["OKR-6"]
invariants: ["INV-4", "INV-6"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["3.2", "7.2"]
refined: true
hitl: false
risk: high
---

# A singer gets chords from the melody alone

## Description

The Studio proposes three progressions for the melody. The singer picks one, replaces single chords, and the harmony follows.

## Requirements

- **E04-REQ-01 (OKR-6) — Auto Chords:** WHEN a take is analysed, the app shall propose three chord progressions for its melody, ranked by confidence.
- **E04-REQ-02 — Chord lane:** The chord lane shall show the chosen progression above the sung notes.
- **E04-REQ-03 — One chord:** WHEN the singer replaces a chord, the app shall keep that chord until the singer changes it.
- **E04-REQ-04 — Harmony follows:** WHEN the singer changes a chord, the planner shall plan the harmony again with that chord.
- **E04-REQ-05 — Fit the chord:** IF a scale-step harmony clashes with the chord under a held chord note, THEN the planner shall move that harmony to the next chord note.
- **E04-REQ-06 — Unsure:** IF the confidence of a chord is below 50 %, THEN its chip shall have a dotted outline.

## Invariants & Boundaries

- Binding invariants: `INV-4` (one choice per note), `INV-6` (the singer decides)
- Must not change: The signature rule, with any chords in the lane (INV-7).

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E04-REQ-01 | Public-domain songs with songbook chords | The right chord in one of three proposals on at least 60 % of beats | Core test |
| E04-REQ-02 | The demo take | Chord names above their notes | Screenshot in CI |
| E04-REQ-03 | Replace a chord, analyse again, restart | The chord is still there | Core test and app test |
| E04-REQ-04 | C to Am under a held note | Planned notes differ only there | Core test |
| E04-REQ-05 | sol over C with a third above; mi–re–do over C | do instead of ti; the signature rule unchanged | Core test |
| E04-REQ-06 | A chord at 40 % | Dotted outline and spoken as unsure | Screenshot and accessibility check |

Verify: In the demo take, replace one chord and play: only the harmony under that chord changes.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-chords/epic-chords.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#studio
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-4, AD-7)
