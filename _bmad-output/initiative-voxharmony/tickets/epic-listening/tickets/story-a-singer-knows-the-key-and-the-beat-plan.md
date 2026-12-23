---
title: 'A singer knows the key and the beat'
type: feature
ticket: 2
created: '2026-12-23'
status: in-progress
baseline_revision: '7f993ab9ba1b7b187e6939e23fe8912d41e95d01'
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

**Traces:** E02-REQ-10, E02-REQ-11, E02-REQ-12, E02-REQ-13, E02-REQ-14, E02-REQ-15, OKR-5, INV-2, INV-6

**Problem:** Notes alone do not say which one is do, or where a bar begins. Version 0.3.0 guessed the key and let nobody correct it.

**Approach:** Rank keys by how the sung time fits Temperley's profiles, find beats by dynamic programming, show both with their confidence, and let the singer replace them. Label notes in movable do.

</frozen-after-approval>

## Implementation Notes

- Built together with story 1; see its notes.
- In a minor key the tonic is la, so the scale needs no altered syllables.
- The confidence of a tempo is how steadily notes fall on one pulse. Free singing scores 0 to 0.03, the test songs above 0.5.
- The first beat of a bar is right in about 80 % of the test cases. A melody alone often fits two readings half a bar apart, so the singer can set it at the playhead.
- Tested on 1,180 real songs, the first key finder was right for only 77 % of whole songs and 58 % of 20-second pieces. It now counts which note follows which, as learned from 4,560 other songs of the WuYun set (CC BY 4.0): 82 and 72 %.
- The tempo was doubled for slow songs. Songs have about one note to a beat; with that knowledge the tempo is right for 86 % of 300 songs, up from 72 %.
- Bars were found by long notes alone and took half of all waltzes for 4/4. They now follow a table of what happens on each beat, learned from 4,307 songs: 95 % right bar length, up from 86 %. My first version of the table took "Twinkle, Twinkle" for a waltz, because it also judged how many quarter notes there are; now only their place in the bar counts.
- Whether chords help to find the bar line was tested too. They add two points, which is within the noise, so listening stays independent of chords.

## Plan Change Log

## Review Triage Log

**2026-12-24, `bmad-review` of E02, E03 and E07 together** (adversarial 43, edge cases 36, verification gaps 45 findings, with much overlap). Outcome in `reviews/review-e02-e03-e07.md`; what waits is in `deferred-work.md`.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all five parts pass, with the OKR lines of this epic at least passable
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
