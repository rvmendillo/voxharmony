---
id: 1
type: story
title: "A singer tunes the lead to the key"
parent: epic-effects
covers: ["E07-REQ-01", "E07-REQ-02", "E07-REQ-03", "E07-REQ-04", "E07-REQ-05", "E07-REQ-06", "E07-REQ-12"]
okrs: ["OKR-3"]
invariants: ["INV-1", "INV-5", "INV-8", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["3.2"]
refined: true
hitl: false
risk: medium
---

# A singer tunes the lead to the key

## Description

Tune moves the sung notes to the key, with a strength and a speed. The harmonies follow, and the recording itself never changes.

## Requirements

- **E07-REQ-01 (OKR-3) — Tune:** WHEN the singer turns on Tune, the app shall move each sung note toward the nearest note of the key in use.
- **E07-REQ-02 — Tune strength:** The Tune strength shall set the share of the distance that is corrected, from 0 to 100 %.
- **E07-REQ-03 — Tune speed:** The Tune speed shall set the time a note takes to reach its target, from 0 to 200 ms.
- **E07-REQ-04 — Vibrato:** WHILE the Tune speed is 80 ms or more, the app shall keep at least 70 % of the vibrato depth.
- **E07-REQ-05 — Hard tune:** WHILE the Tune speed is 0 ms at full strength, the app shall hold each note within 10 cents of its target.
- **E07-REQ-06 — Harmonies follow:** WHILE Tune is on, the harmony voices shall follow the tuned lead.
- **E07-REQ-12 — Kept with the take:** WHEN a take is opened again, the app shall restore its Tune settings with its effects.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-5` (heard is exported), `INV-8` (no clipping), `INV-10` (original kept)
- Must not change: The recording file, and every take that has Tune off.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E07-REQ-01, E07-REQ-02 | Notes 40 cents flat at strengths 0, 50 and 100 % | 40, 20 and 0 cents left, within 5 cents | Core test; librosa |
| E07-REQ-03 | A step of one tone at speeds 0, 50 and 200 ms | The time to 63 % of the step follows the speed | Core test |
| E07-REQ-04 | Vibrato of 50 cents at 100 ms | At least 35 cents left | Core test |
| E07-REQ-05 | A slide and vibrato at 0 ms | Within 10 cents of the scale notes, outside the first 20 ms of a note | Core test |
| E07-REQ-06 | A lead 40 cents flat with Pop Solfège | Thirds between tuned lead and voice, within 10 cents | Core test; librosa |
| E07-REQ-12 | Choose, close, open | The same settings and the same sound | Core test and app test |

Verify: Sing the demo 40 cents flat, turn on Tune at full strength: librosa reads every note within 10 cents of the key.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-effects/epic-effects.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-3, AD-4, AD-9, AD-13)
