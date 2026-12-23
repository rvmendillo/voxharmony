---
type: epic
title: "Effects"
parent: initiative-voxharmony
covers: ["CAP-9"]
okrs: ["OKR-3"]
invariants: ["INV-1", "INV-5", "INV-8", "INV-10"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-your-voice-in-harmony"]
refined: true
risk: medium
---

# Effects

## Description

A singer tunes the lead to the key, from a gentle touch to the hard-tuned sound, and gives the lead and the harmonies vocal effects.

## Outcome

A singer gets a finished vocal sound on the phone, and can always go back to the plain recording.

## OKRs

| ID | Measure | Baseline | Passable | Good | Excellent | How Measured | Owning Stories |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OKR-3 | In tune: distance from the planned pitch | one step per 46 ms | 10 cents | 5 cents | 2 cents | Core test with a separate pitch reader | S1 |

## Invariants

- **INV-1 — Own voice:** The app shall build every harmony voice from the singer's own take.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Requirements

- **E07-REQ-01 (OKR-3) — Tune:** WHEN the singer turns on Tune, the app shall move each sung note toward the nearest note of the key in use.
- **E07-REQ-02 — Tune strength:** The Tune strength shall set the share of the distance that is corrected, from 0 to 100 %.
- **E07-REQ-03 — Tune speed:** The Tune speed shall set the time a note takes to reach its target, from 0 to 200 ms.
- **E07-REQ-04 — Vibrato:** WHILE the Tune speed is 80 ms or more, the app shall keep at least 70 % of the vibrato depth.
- **E07-REQ-05 — Hard tune:** WHILE the Tune speed is 0 ms at full strength, the app shall hold each note within 10 cents of its target.
- **E07-REQ-06 — Harmonies follow:** WHILE Tune is on, the harmony voices shall follow the tuned lead.
- **E07-REQ-07 — Effect presets:** The app shall offer at least ten effect presets for the lead and for the harmony voices.
- **E07-REQ-08 — Amount and size:** WHILE the take plays, the app shall apply changes of effect amount or room size within 100 ms.
- **E07-REQ-09 — Voice types:** WHEN the singer picks a deeper or brighter voice type, the app shall move the formants without moving the notes.
- **E07-REQ-10 — Off means off:** WHILE every effect is off, the mixer shall pass the voices unchanged.
- **E07-REQ-11 — No clicks:** WHEN the singer changes an effect during playback, the mixer shall cross over within 50 ms.
- **E07-REQ-12 — Kept with the take:** WHEN a take is opened again, the app shall restore its Tune settings with its effects.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer tunes the lead to the key | E07-REQ-01, E07-REQ-02, E07-REQ-03, E07-REQ-04, E07-REQ-05, E07-REQ-06, E07-REQ-12 | INV-1, INV-5, INV-8, INV-10 | OKR-3 |
| **S2** | A singer gives the voices effects | E07-REQ-07, E07-REQ-08, E07-REQ-09, E07-REQ-10, E07-REQ-11 | INV-1, INV-5, INV-8, INV-10 | – |

## Done when

- A take sung 40 cents flat sounds in tune at full strength, measured by librosa and by the core tests.
- Every preset renders without clipping (INV-8), and the export equals the preview (INV-5).
- With everything off, the lead is the recording, sample for sample (INV-10).
- The harmonies stay in tune with the tuned lead.

## Boundaries

- Non-goal: drawing notes by hand.
- Non-goal: effects that need another person's voice or a server.
- Touch point: the shifter and the mixer — extended, not replaced (AD-4, AD-6); owner: epic-your-voice-in-harmony.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
