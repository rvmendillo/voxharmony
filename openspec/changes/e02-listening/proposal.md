## Why

BMAD epic E02, Listening (`_bmad-output/initiative-voxharmony/tickets/epic-listening/epic-listening.md`). A singer sees the notes they sang, by name and in solfège, with the key and the tempo, and can correct both.

## What Changes

- Pitch tracker, tuning and note finder
- Basic Pitch onsets and the several-voices warning
- Note view with waveform, pitch trace and notes
- Key finder with three candidates and the singer's choice
- Beat finder with tap tempo
- Solfège labels

## Capabilities

- `listening`: E02-REQ-01, E02-REQ-02, E02-REQ-03, E02-REQ-04, E02-REQ-05, E02-REQ-06, E02-REQ-07, E02-REQ-08, E02-REQ-09, E02-REQ-10, E02-REQ-11, E02-REQ-12, E02-REQ-13, E02-REQ-14, E02-REQ-15

## Constitution check

- II: the Basic Pitch model runs on the device.
- III: tests sing with synthetic voices and public-domain melodies written as notes.
- V: key and tempo show their confidence and can be replaced.
- VI: the analysis lives in VoxCore and runs on Linux.
- VIII: Basic Pitch is listed with its licence, in the app too.

## Impact

- OKR-4 and OKR-5 are at least passable in core tests, and OKR-7 is measured in the simulator.
- A sung C major scale shows do, re, mi, fa, sol, la, ti, do in the note view.
- A chosen key and tempo survive a restart and a new analysis (INV-6).
- The analysis gives notes with and without the Basic Pitch model.
