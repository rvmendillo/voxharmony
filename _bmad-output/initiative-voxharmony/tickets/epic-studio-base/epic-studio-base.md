---
type: epic
title: "Studio base"
parent: initiative-voxharmony
covers: ["CAP-1"]
okrs: []
invariants: ["INV-2", "INV-3", "INV-9"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: []
refined: true
risk: medium
---

# Studio base

## Description

A singer records or imports a take, plays it back and finds it again later, in the branded app. Every push produces an IPA that can be installed.

## Outcome

A singer keeps sung takes in VoxHarmony Studio and plays them back, from a build made in this repository.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.
- **INV-9 — No audio in the repository:** IF an audio file is tracked in the repository, THEN the repository check shall fail.

## Requirements

- **E01-REQ-01 — Record:** WHEN the singer taps Record, the app shall record the microphone into a new take.
- **E01-REQ-02 — Import:** WHEN the singer picks an audio or video file, the app shall copy its sound into a new take.
- **E01-REQ-03 — Play:** WHEN the singer taps Play, the app shall play the open take from the playhead.
- **E01-REQ-04 — List:** The app shall list every take with its name, date and length, newest first.
- **E01-REQ-05 — Rename:** WHEN the singer renames a take, the app shall keep the new name after a restart.
- **E01-REQ-06 — Delete:** WHEN the singer confirms a delete, the app shall remove the take with every file made from it.
- **E01-REQ-07 — Old recordings:** WHEN the app opens, the app shall list the recordings that version 0.3.0 left on the device.
- **E01-REQ-08 — Microphone refused:** IF microphone access is refused, THEN the app shall offer a button that opens Settings.
- **E01-REQ-09 — Unreadable file:** IF a picked file holds no readable sound, THEN the app shall say so without adding a take.
- **E01-REQ-10 — Interrupted recording:** IF a call or another app interrupts a recording, THEN the app shall keep the recorded sound as a take.
- **E01-REQ-11 — Brand:** The first screen shall show the VoxHarmony Studio mark, its name and the signature "by Rey".
- **E01-REQ-12 — IPA:** WHEN a push passes every check, the pipeline shall publish an unsigned IPA.
- **E01-REQ-13 — IPA check:** IF the IPA lacks an expected part, THEN the pipeline shall fail.
- **E01-REQ-14 — Longest take:** WHEN a recording reaches 10 minutes, the app shall stop the recording and keep the take.
- **E01-REQ-15 — Too long:** IF a picked file is longer than 10 minutes, THEN the app shall say so without adding a take.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer keeps takes in the app | E01-REQ-01, E01-REQ-02, E01-REQ-03, E01-REQ-04, E01-REQ-05, E01-REQ-06, E01-REQ-07, E01-REQ-08, E01-REQ-09, E01-REQ-10, E01-REQ-11, E01-REQ-12, E01-REQ-13, E01-REQ-14, E01-REQ-15 | INV-2, INV-3, INV-9 | – |

## Done when

- A build from this repository opens on an iPhone simulator, records, imports, lists and plays a take.
- Recordings in the 0.3.0 folder appear in the list, and are still there after the app has run (INV-3).
- CI publishes an IPA whose contents were checked, and fails when an audio file is tracked (INV-9).
- The project holds no networking code (INV-2).

## Boundaries

- Non-goal: analysing the take; that is epic-listening.
- Touch point: the take document — other epics add their fields; owner: epic-studio-base.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
