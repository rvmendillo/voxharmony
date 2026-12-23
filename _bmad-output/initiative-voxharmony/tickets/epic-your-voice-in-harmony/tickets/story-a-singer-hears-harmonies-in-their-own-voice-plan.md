---
title: 'A singer hears harmonies in their own voice'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: 'c1f3d2d2f0f4f12988c2a7acf0f5ccffd1fd3997'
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

**Traces:** E03-REQ-01, E03-REQ-02, E03-REQ-03, E03-REQ-04, E03-REQ-05, E03-REQ-06, E03-REQ-07, E03-REQ-08, E03-REQ-09, E03-REQ-10, E03-REQ-11, E03-REQ-12, OKR-1, OKR-2, OKR-3, OKR-7, INV-1, INV-4, INV-5, INV-7, INV-8

**Problem:** Version 0.3.0 shifted the whole sound, so the harmonies sounded like someone else, came late and jumped between notes.

**Approach:** Plan one harmony note per sung note, then sing it with the recording itself: every pitch period keeps its vowel and moves to its new place. Three styles from 0.3.0 come first.

</frozen-after-approval>

## Implementation Notes

- Route: this session builds both stories of the epic together; they share the mixer. One quick review covers the epic.
- The first shifter was plain TD-PSOLA. Compared with the synthetic voice really singing the target pitch, it lost resonances that lie between two overtones ("i" and "u" most). Splitting pulse and mouth by linear prediction halved the error, so it replaced the first one (AD-9 changed).
- Periods are centred on the pulse of the vocal folds, not on the loudest swing. That took the last vowel below the 10 % limit.
- The app was tested on 40 real singers from a public dataset (vocadito, CC BY 4.0, kept outside the repository). Two recordings crashed the pitch tracker: a buffer was too short for very low sounds. Fixed, with a test of strange sounds.
- The same data showed that my "second look" at the pitch, which had raised the synthetic score to 99 %, was worse on real voices (81 instead of 93 % within 20 cents). It is gone. So are the onsets of the Basic Pitch model.
- Notes agree with the musicians who marked them on 88 % of the sung time. The two musicians agree with each other on 91 %.
- A harmony voice is brought to the loudness of the singer, because other overtones carry another strength.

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
