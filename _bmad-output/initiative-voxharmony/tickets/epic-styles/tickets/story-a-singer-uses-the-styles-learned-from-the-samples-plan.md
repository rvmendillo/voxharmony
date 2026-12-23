---
title: 'A singer uses the styles learned from the samples'
type: feature
ticket: 1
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

**Traces:** E05-REQ-01, E05-REQ-02, E05-REQ-03, E05-REQ-04, E05-REQ-05, E05-REQ-06, INV-1, INV-4, INV-7

**Problem:** Three styles sound alike after a while, and the owner has recordings of harmonies that the app cannot sing yet.

**Approach:** Let voices stand in the chord around the lead, by the role of the lead note in it, and check the shares of intervals against those measured in the samples.

</frozen-after-approval>

## Implementation Notes

- A voice counts notes of the chord from the lead. Passing notes up to 0.6 s leave it where it is; longer ones move the chord along in scale steps.
- In mi, re, do the chord counts as that of do. The Triad then gives do, la, sol by itself, and sol, fa, mi an octave lower.
- Largest gap to a sample: 14 points (pentatonic fourths).

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
