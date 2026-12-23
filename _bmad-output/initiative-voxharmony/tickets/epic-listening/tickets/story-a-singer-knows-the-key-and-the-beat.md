---
id: 2
type: story
title: "A singer knows the key and the beat"
parent: epic-listening
covers: ["E02-REQ-10", "E02-REQ-11", "E02-REQ-12", "E02-REQ-13", "E02-REQ-14", "E02-REQ-15"]
okrs: ["OKR-5"]
invariants: ["INV-2", "INV-6"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer knows the key and the beat

## Description

The Studio names the key and the tempo with a confidence, labels the notes in solfège, and lets the singer correct both.

## Requirements

- **E02-REQ-10 (OKR-5) — Key candidates:** WHEN a take is analysed, the app shall show the three likeliest keys with a confidence each.
- **E02-REQ-11 — Key choice:** WHEN the singer picks a key, the app shall use that key until the singer picks another.
- **E02-REQ-12 — Solfège:** The note view shall label each sung note with its movable-do syllable in the key in use.
- **E02-REQ-13 — Tempo:** WHEN a take is analysed, the app shall estimate its tempo and first beat with a confidence.
- **E02-REQ-14 — Tempo choice:** WHEN the singer sets or taps a tempo, the app shall use that tempo until the singer changes it.
- **E02-REQ-15 — No beat:** IF the tempo confidence is below 50 %, THEN the tempo chip shall read "Free".

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-6` (the singer decides)
- Must not change: The sung notes found by the first story.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E02-REQ-10 | Public-domain folk songs, each in 12 keys | The right key first for at least 90 %, confidences sum to at most 100 % | Core test |
| E02-REQ-11 | Pick G major, analyse again, restart | G major is still in use | Core test and app test |
| E02-REQ-12 | C major scale; D♭ in C major | do to do; ra or di | Core test |
| E02-REQ-13 | Melodies sung at 72, 96 and 128 beats per minute | Tempo within 3 %, or half or double of it | Core test |
| E02-REQ-14 | Tap at 100 beats per minute; type 88 | Tempo in use within 2 %; exactly 88 | Core test |
| E02-REQ-15 | Free singing without a beat | The chip reads "Free" | Core test and screenshot |

Verify: Open the demo take, change the key from C to G: do moves to the G notes at once and is still there after a restart.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-listening/epic-listening.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#studio
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-3, AD-7)
