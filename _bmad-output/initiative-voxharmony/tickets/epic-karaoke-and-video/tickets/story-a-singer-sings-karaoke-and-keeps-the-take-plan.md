---
title: 'A singer sings karaoke and keeps the take'
type: feature
ticket: 1
created: '2026-12-25'
status: built
baseline_revision: 'ca21e57d8671ee04b365f8dee2f6154b8cfa6438'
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

**Traces:** E11-REQ-01, E11-REQ-02, E11-REQ-03, E11-REQ-04, E11-REQ-05, E11-REQ-06, E11-REQ-07, E11-REQ-13, INV-2, INV-3, INV-5, INV-10

**Problem:** The owner wants to sing karaoke in the app, with songs from the device, lyrics, a pitch guide with points and live effects.

**Approach:** Songs live in a folder of their own. Singing gives a normal take with the song as a track, so everything in the Studio works with it.

</frozen-after-approval>

## Implementation Notes

- Turning the singer down compares both sides of the song, frequency by frequency. Below 110 Hz the middle stays, for bass and kick. In a test the voice falls by more than 26 dB.
- Points count an octave higher or lower as right. Four fifths of a note in tune give all its points.
- The live pitch is quick rather than exact. What the app keeps about a take still comes from the pitch tracker.
- The own voice is played back only with a wire: Bluetooth is late, and a speaker would howl. When the headphones are pulled out, its volume goes to zero at once.
- The voice is saved before the song and the film are copied, so a failure there never costs the take.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
