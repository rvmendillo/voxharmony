---
title: 'A singer sees the notes they sang'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: '7f993ab9ba1b7b187e6939e23fe8912d41e95d01'
route: 'oneshot'
route_source: 'pinned'
risk: 'high'
review: ''
review_source: ''
lenses_ran: []
review_loop_iteration: 0
context:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
  - .specify/memory/constitution.md
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Traces:** E02-REQ-01, E02-REQ-02, E02-REQ-03, E02-REQ-04, E02-REQ-05, E02-REQ-06, E02-REQ-07, E02-REQ-08, E02-REQ-09, OKR-4, OKR-7, INV-2, INV-6

**Problem:** The app plays a take but does not know what was sung. Every later epic needs the melody as notes.

**Approach:** Listen to the take on the device: a pitch tracker, tuning and note finder in the core, helped by the Basic Pitch model for new attacks and for several voices. Show waveform, pitch and notes in one view that scrolls, zooms and follows the music.

</frozen-after-approval>

## Implementation Notes

- Route: this session builds both stories of the epic together, because they share one screen and one analysis. One quick review covers the epic (plan of 2026-12-23, decision 4).
- Pitch is found by autocorrelation with a best path (Boersma 1993), not YIN. On the same test voices it matched Praat, which uses the same method, and beat it on high voices.
- A second look measures each period again on the sound without the vowel's resonances (linear prediction). That raised frames within 20 cents from 94 to 97 % to 98.7 to 99.7 %.
- Notes come from a best path over "singing note n" and "resting". Repeats of one pitch are cut where the average level of all bands dips; single bands move with vibrato and vowels, their average does not.
- 40 real singers (vocadito) changed two decisions: the "second look" and the onsets of the Basic Pitch model were removed, because both made real voices worse. See the plan of story 3.1.
- The model only has to tell whether several voices sound. It hears at most ten windows of two seconds from all over the take, so its time no longer grows with the take. Reading everything took 13 s for a minute on the simulator of the pipeline.
- The first Mac run crashed on three voices at once: together they have a very low common period, which overran the same buffer as low sounds do.
- The share of notes that sound together was measured: solo voices 0 to 1 %, the owner's four samples 52 to 73 %. The warning starts at 20 %.

## Plan Change Log

## Review Triage Log

**2026-12-24, `bmad-review` of E02, E03 and E07 together** (adversarial 43, edge cases 36, verification gaps 45 findings, with much overlap). Outcome in `reviews/review-e02-e03-e07.md`; what waits is in `deferred-work.md`.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all five parts pass, with the OKR lines of this epic at least passable
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
