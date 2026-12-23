---
type: epic
title: "Listening"
parent: initiative-voxharmony
covers: ["CAP-2"]
okrs: ["OKR-4", "OKR-5", "OKR-7"]
invariants: ["INV-2", "INV-6"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-studio-base"]
refined: true
risk: high
---

# Listening

## Description

A singer sees the notes they sang, by name and in solfège, with the key and the tempo, and can correct both.

## Outcome

A singer reads their own melody as notes, solfège, key and tempo, with at least 95 % of voiced frames within 20 cents.

## OKRs

| ID | Measure | Baseline | Passable | Good | Excellent | How Measured | Owning Stories |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OKR-4 | Melody read right: share of voiced frames within 20 cents | whole semitones only | 95 % | 98 % | 99.5 % | Core test on synthetic singing in five ranges, on average; repeated on 40 real singers when the tracker changes | S1 |
| OKR-5 | Key read right: first choice on folk songs moved through 12 keys | not measured | 90 % | 95 % | 100 % | Core test on public-domain melodies | S2 |
| OKR-7 | Short wait: from the end of a 60-second take to the first harmony | not measured | 20 s | 10 s | 5 s | Timed simulator test, then the owner's phone | S1 |

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-6 — The singer decides:** The app shall let the singer replace every estimated key, tempo and chord.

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
- **E02-REQ-10 (OKR-5) — Key candidates:** WHEN a take is analysed, the app shall show the three likeliest keys with a confidence each.
- **E02-REQ-11 — Key choice:** WHEN the singer picks a key, the app shall use that key until the singer picks another.
- **E02-REQ-12 — Solfège:** The note view shall label each sung note with its movable-do syllable in the key in use.
- **E02-REQ-13 — Tempo:** WHEN a take is analysed, the app shall estimate its tempo and first beat with a confidence.
- **E02-REQ-14 — Tempo choice:** WHEN the singer sets or taps a tempo, the app shall use that tempo until the singer changes it.
- **E02-REQ-15 — No beat:** IF the tempo confidence is below 50 %, THEN the tempo chip shall read "Free".

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer sees the notes they sang | E02-REQ-01, E02-REQ-02, E02-REQ-03, E02-REQ-04, E02-REQ-05, E02-REQ-06, E02-REQ-07, E02-REQ-08, E02-REQ-09 | INV-2, INV-6 | OKR-4, OKR-7 |
| **S2** | A singer knows the key and the beat | E02-REQ-10, E02-REQ-11, E02-REQ-12, E02-REQ-13, E02-REQ-14, E02-REQ-15 | INV-2, INV-6 | OKR-5 |

## Done when

- OKR-4 and OKR-5 are at least passable in core tests, and OKR-7 is measured in the simulator.
- A sung C major scale shows do, re, mi, fa, sol, la, ti, do in the note view.
- A chosen key and tempo survive a restart and a new analysis (INV-6).
- The analysis gives notes with and without the Basic Pitch model.

## Boundaries

- Non-goal: chords; that is epic-chords.
- Touch point: key and tempo in the take document — read by epic-your-voice-in-harmony, epic-chords and epic-styles; owner: epic-listening.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
