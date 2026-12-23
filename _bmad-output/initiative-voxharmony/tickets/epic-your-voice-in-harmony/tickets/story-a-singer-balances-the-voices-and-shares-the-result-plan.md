---
title: 'A singer balances the voices and shares the result'
type: feature
ticket: 2
created: '2026-12-23'
status: in-progress
baseline_revision: 'c1f3d2d2f0f4f12988c2a7acf0f5ccffd1fd3997'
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

**Traces:** E03-REQ-13, E03-REQ-14, E03-REQ-15, E03-REQ-16, E03-REQ-17, E03-REQ-18, INV-1, INV-4, INV-5, INV-7, INV-8

**Problem:** Harmonies need their own balance, and the result has to leave the app without changing on the way.

**Approach:** One mixer in the core with level, place, mute, solo and a limiter that looks ahead. The preview pulls blocks from it; the export pulls the same blocks from a copy.

</frozen-after-approval>

## Implementation Notes

- The screen hands the audio thread only numbers (`MixControls`), so nothing there has to wait or free memory.
- The limiter knows the next 5 ms, because all stems are in memory. The mix has no delay.
- A slider writes to disk when the finger lifts, not at every step.

## Plan Change Log

## Review Triage Log

**2026-12-24, `bmad-review` of E02, E03 and E07 together** (adversarial 43, edge cases 36, verification gaps 45 findings, with much overlap). Outcome in `reviews/review-e02-e03-e07.md`; what waits is in `deferred-work.md`.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all five parts pass, with the OKR lines of this epic at least passable
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
- Rendered voices measured with Praat
