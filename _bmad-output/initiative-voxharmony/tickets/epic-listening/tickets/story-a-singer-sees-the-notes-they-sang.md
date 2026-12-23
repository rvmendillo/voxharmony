---
id: 1
type: story
title: "A singer sees the notes they sang"
parent: epic-listening
covers: ["E02-REQ-01", "E02-REQ-02", "E02-REQ-03", "E02-REQ-04", "E02-REQ-05", "E02-REQ-06", "E02-REQ-07", "E02-REQ-08", "E02-REQ-09"]
okrs: ["OKR-4", "OKR-7"]
invariants: ["INV-2", "INV-6"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["1.1"]
refined: true
hitl: false
risk: high
---

# A singer sees the notes they sang

## Description

After recording or importing, a singer sees the waveform, the pitch trace and the sung notes. The app says so when a take holds several voices or no melody.

## Requirements

- **E02-REQ-01 (OKR-4) — Pitch trace:** WHEN a take is analysed, the app shall place at least 95 % of voiced frames within 20 cents of the sung pitch.
- **E02-REQ-02 — Tuning:** WHEN a take is analysed, the app shall measure the singer's tuning offset to within 5 cents.
- **E02-REQ-03 — Sung notes:** WHEN a take is analysed, the app shall list its sung notes with start, end and pitch.
- **E02-REQ-04 — Repeated notes:** WHEN one pitch is sung twice with a new attack, the app shall list two sung notes.
- **E02-REQ-05 — Note view:** The note view shall draw the waveform, the pitch trace and the sung notes against time.
- **E02-REQ-06 — Several voices:** IF several voices sound together in a take, THEN the app shall warn that harmonies work best with one voice.
- **E02-REQ-07 — No melody:** IF a take holds no steady pitch, THEN the app shall explain which recordings work.
- **E02-REQ-08 — Without the model:** IF the Basic Pitch model cannot run, THEN the app shall find the sung notes from the pitch trace alone.
- **E02-REQ-09 (OKR-7) — Analysis time:** WHEN a 60-second take ends, the app shall finish its analysis within 10 seconds.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-6` (the singer decides)
- Must not change: Recording, import and playback from epic-studio-base.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E02-REQ-01 | Synthetic singing with vibrato, slides and breath, 80 to 900 Hz | At least 95 % of voiced frames within 20 cents | Core test against the known pitch |
| E02-REQ-02 | The same melody at −40, −18, 0 and +35 cents | Offset within 5 cents each time | Core test |
| E02-REQ-03 | Eight written melodies | Same pitches in the same order, starts within 60 ms | Core test |
| E02-REQ-04 | do do do, with and without a gap | Three notes | Core test |
| E02-REQ-05 | The demo take | Waveform, trace and notes drawn | Screenshot in CI |
| E02-REQ-06 | One voice; three voices together | No warning; warning | Core test with Basic Pitch events; app test with the model |
| E02-REQ-07 | Noise; silence | The message from EXPERIENCE.md | Core test and app test |
| E02-REQ-08 | Analysis with no note events | The same notes for clean singing | Core test |
| E02-REQ-09 | A 60-second take | Under 10 s in a release build | Timed app test in CI |

Verify: Open the demo take in the simulator: the notes on the screen match the written melody, note for note.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-listening/epic-listening.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#studio
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#state-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-1, AD-2, AD-3)
