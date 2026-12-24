---
title: 'A singer adds instruments and a backing from the chords'
type: feature
ticket: 2
created: '2026-12-24'
status: built
baseline_revision: '7313ec15f16dc2ecbd1cb6c0f451bb0ef9bf7dd7'
route: 'oneshot'
route_source: 'pinned'
risk: 'medium'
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

**Traces:** E10-REQ-05, E10-REQ-06, E10-REQ-07, E10-REQ-08, E10-REQ-10, E10-REQ-11, INV-2, INV-5, INV-8

**Problem:** A song of voices alone lacks a pulse and a floor, and the owner asked for the tools of a workstation.

**Approach:** Store parts in beats, play them offline into the sound of a track, and let the mixer treat them like any other.

</frozen-after-approval>

## Implementation Notes

- The synthesizer comes from the owner's app MaiChart. It plays GeneralUser GS, which the build fetches with a checksum, because no samples may be in the repository.
- The Mouth kit needs no sound bank and works everywhere.
- All fourteen instruments were measured with the pitch tracker: each within a third of a semitone.
- Harmony notes keep the times of the singer, so only their pitch can move.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
