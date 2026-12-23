---
title: 'A singer adds jazz colour and improvised lines'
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

**Traces:** E05-REQ-07, E05-REQ-08, E05-REQ-09, E05-REQ-10, E05-REQ-11, INV-1, INV-4, INV-7

**Problem:** Every harmony so far moves with the words. Jazz needs colours of the chord, and a voice of its own.

**Approach:** Choose thirds, sevenths and ninths as the smoothest line over the whole take, and let one voice run under long notes from a seed.

</frozen-after-approval>

## Implementation Notes

- The ad-lib is no part of two styles only, as the ticket first said, but can join every style. It keeps its balance when the style changes.
- A single beat gets two or three notes, a longer note up to nine, never faster than 0.11 s each.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
