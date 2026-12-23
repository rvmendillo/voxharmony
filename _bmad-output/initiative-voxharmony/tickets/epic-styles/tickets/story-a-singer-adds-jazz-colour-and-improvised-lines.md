---
id: 2
type: story
title: "A singer adds jazz colour and improvised lines"
parent: epic-styles
covers: ["E05-REQ-07", "E05-REQ-08", "E05-REQ-09", "E05-REQ-10", "E05-REQ-11"]
okrs: []
invariants: ["INV-1", "INV-4", "INV-7"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer adds jazz colour and improvised lines

## Description

Jazz Color and Pop + Jazz sing chord colours, and held notes grow improvised runs that the singer can re-roll.

## Requirements

- **E05-REQ-07 — Jazz Color:** WHILE Jazz Color plays, its voices shall sing thirds, sevenths or ninths of the chord in use.
- **E05-REQ-08 — Pop + Jazz:** The app shall offer Pop + Jazz with a scale third above and jazz notes around the lead.
- **E05-REQ-09 — Improvised line:** WHEN a sung note lasts at least one beat, the improvised voice shall move through chord and scale notes.
- **E05-REQ-10 — In key:** The improvised voice shall start and end every run on a chord note.
- **E05-REQ-11 — Re-roll:** WHEN the singer taps Re-roll, the app shall replace the improvised line with a new one.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-4` (one choice per note), `INV-7` (signature rule)
- Must not change: The lead and the voices of other styles.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E05-REQ-07 | Test melodies with seventh chords | Only thirds, sevenths and ninths on held notes | Core test |
| E05-REQ-08 | The style list | Three voices with the 0.3.0 levels and pans | Core test |
| E05-REQ-09 | A held note of two beats; short notes | A run of at least three notes; no run | Core test |
| E05-REQ-10 | A thousand seeded runs | All start and end on a chord note | Core test |
| E05-REQ-11 | Two seeds | Different lines; the same seed gives the same line | Core test and app test |

Verify: Tap Re-roll twice on the demo take: the line changes both times and every run ends on a chord note.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-styles/epic-styles.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#key-flows
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-4, AD-8)
