---
title: 'A singer builds a song from several tracks'
type: feature
ticket: 1
created: '2026-12-24'
status: built
baseline_revision: '7313ec15f16dc2ecbd1cb6c0f451bb0ef9bf7dd7'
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

**Traces:** E09-REQ-01, E09-REQ-02, E09-REQ-03, E09-REQ-04, E09-REQ-05, E09-REQ-06, E09-REQ-07, E09-REQ-08, E09-REQ-09, E09-REQ-10, E09-REQ-11, E09-REQ-12, INV-3, INV-5, INV-8, INV-10

**Problem:** One melody with its harmonies is not yet a song.

**Approach:** Tracks with clips live in the take, become trimmed sounds off the audio thread, and join the mixer as channels of their own.

</frozen-after-approval>

## Implementation Notes

- Tracks are stored as whole numbers from their first clip to the last one. Twelve full tracks of ten minutes would need 635 MB, but a part of a song needs a fraction.
- Loop works inside the mixer, so rooms ring over the seam. Exports know no loop.
- Any track can lead. The first recording then becomes a track. The harmonies of now can be kept as tracks before that, which is how a choir grows.
- Every gesture has a button. Undo keeps whole takes and works in both views.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
