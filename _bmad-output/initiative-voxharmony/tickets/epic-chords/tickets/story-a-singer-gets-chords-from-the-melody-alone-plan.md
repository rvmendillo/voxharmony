---
title: 'A singer gets chords from the melody alone'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: 'd4efca494dc6a5236875433b7516beb4bcbacac4'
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

**Traces:** E04-REQ-01, E04-REQ-02, E04-REQ-03, E04-REQ-04, E04-REQ-05, E04-REQ-06, OKR-6, INV-4, INV-6, INV-7

**Problem:** Harmonies in plain scale steps clash where the song has a chord that does not hold the note.

**Approach:** Propose three progressions from the melody, key and beat, show the chosen one above the notes, and let the singer replace any chord. Under a held note of the chord, a clashing voice moves on to the next note of the chord.

</frozen-after-approval>

## Implementation Notes

- The first version had chord habits that I had written down by hand. On 535 real songs it named the songbook chord first for 47 % of the half bars, and within three proposals for 69 %. Habits counted in 2,203 other songs (WuYun set, CC BY 4.0) give 50 and 73 %.
- Tried and dropped, because they added nothing on songs that were left out: a model that hears the neighbouring bars, habits over three chords, and the place in a phrase. About half is the limit, because several chords suit a melody. That is why the app offers three.
- The chance of each chord comes from everything before and after it, and it is honest: chords that get 57 % are right in 53 %, those with 88 % in 76 %.
- When the melody dwells on the seventh, the chord is written with it, so the seventh counts as a note of the chord.
- "Mi, re, do" is exempt from fitting. A test covers all keys, roots and kinds of chord (INV-7).
- A replaced chord is kept by its time, not by its number, so it survives another key, tempo, progression and analysis.
- `Arrangement` now holds the planned notes themselves. Voices are sung again only when a note really changes.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass, with OKR-6 at least passable
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
