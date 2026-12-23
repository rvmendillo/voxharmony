---
title: 'A singer records over the music'
type: feature
ticket: 2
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

**Traces:** E09-REQ-13, E09-REQ-14, E09-REQ-15, E09-REQ-16, E09-REQ-17, INV-3, INV-5, INV-8, INV-10

**Problem:** A second part has to be sung to the first one, and has to land where it was sung.

**Approach:** Play and record on one clock, compare the times of both, and cut the count-in off without deleting it.

</frozen-after-approval>

## Implementation Notes

- The recorder notes when its first sample came in, the player which frame was taken when. The rest is subtraction, tested without a device.
- A control in the tempo sheet moves later recordings by up to 200 ms, because some headphones report a wrong delay.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
