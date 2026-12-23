---
title: 'A singer tunes the lead to the key'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: '5bc93b8d74e76165a810b494f71651164ab4bbf3'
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

**Traces:** E07-REQ-01, E07-REQ-02, E07-REQ-03, E07-REQ-04, E07-REQ-05, E07-REQ-06, E07-REQ-12, OKR-3, INV-1, INV-5, INV-8, INV-10

**Problem:** A melody that is sung a little off key makes every harmony sound off key too.

**Approach:** Work out how far each moment of the lead is from its note, and move the lead by a share of that with the shifter that already sings the harmonies. The harmonies follow the same correction. The recording file is never touched.

</frozen-after-approval>

## Implementation Notes

- Route: both stories of the epic are built together, because they share the mixer and the sheet.
- The correction follows its target like a hand on the pitch: the slower it is, the more vibrato and slides get through. After a rest it starts again from where the singer is.
- A note that lies between two notes of the key goes to the nearer one. In a minor key the raised seventh stays, because it leads home. A pitch more than 3.5 semitones away from its note is an ornament or a wrong reading and stays.
- Harmony notes are planned from the corrected notes, so a third stays a third after a wrong note was put right.
- Checked with Praat on 14 real singers: 36 % of their held notes were within 20 cents of the key, 66 % after Pop, 98 % after Hard. Their voices stay as clear as they were (19.5 dB harmonics to noise before, 19.4 and 20.0 after).

## Plan Change Log

## Review Triage Log

**2026-12-24, `bmad-review` of E02, E03 and E07 together** (adversarial 43, edge cases 36, verification gaps 45 findings, with much overlap). Outcome in `reviews/review-e02-e03-e07.md`; what waits is in `deferred-work.md`.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
- Tuned takes measured with Praat
