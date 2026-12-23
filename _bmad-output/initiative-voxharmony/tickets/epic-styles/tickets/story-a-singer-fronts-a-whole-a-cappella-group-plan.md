---
title: 'A singer fronts a whole a cappella group'
type: feature
ticket: 3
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

**Traces:** E05-REQ-12, E05-REQ-13, E05-REQ-14, E05-REQ-15, E05-REQ-16, INV-1, INV-4, INV-7

**Problem:** The owner asked for a cappella first. A group needs a bass, more parts, and a beat.

**Approach:** A bass rule for the root of the chord, a larger head for it, humming through a low filter, and a beatbox made by the app.

</frozen-after-approval>

## Implementation Notes

- The bass moves to the nearest root, so it does not leap with the lead.
- Humming leaves out all sounds without pitch and keeps the level of the voice.
- The beatbox follows the beats that were heard, so it breathes with the singer. Its sounds are synthetic, three of each kind.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
