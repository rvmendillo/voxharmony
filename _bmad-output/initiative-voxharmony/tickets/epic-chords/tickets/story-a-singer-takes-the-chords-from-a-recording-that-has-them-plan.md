---
title: 'A singer takes the chords from a recording that has them'
type: feature
ticket: 2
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

**Traces:** E04-REQ-07, E04-REQ-08, E04-REQ-09, E04-REQ-10, E04-REQ-11, E04-REQ-12, INV-4, INV-6

**Problem:** Often the chords exist already, in the song that the singer sings or in a guitar beside the voice. Guessing them from the melody throws that away.

**Approach:** Read chords and beat from sound. A picked song is lined up with the take by finding the same recording in it, or by the notes when somebody else sings. The song plays along only in the preview.

</frozen-after-approval>

## Implementation Notes

- My first reader was right for 97 % of a synthetic guitar and for only 63 % of 180 real guitar recordings (GuitarSet). Learned weights and the notes of the Basic Pitch model bring 80 % on pieces that were left out. With voice and piano (Schubert Winterreise Dataset) it is 62 %, up from 54 %.
- The model also shows sevenths and chords without a third. Without the model, the app stays with major and minor.
- A take in a song is found by matching the waveforms with all frequencies equally loud. 20 of 20 real singers were found inside real guitar pieces, to the sample, also with a room effect on the voice. Unrelated songs stand out half as much and never agree between passages.
- The song plays through a wrapper around the mixer that only the player gets. Exports pull the mixer itself, so REQ-11 holds by construction, and a test compares the file with the mix.
- A guitar behind the voice led the pitch tracker to lower octaves, where voice and chord repeat together. A stronger liking for short periods raised the right pitches on 20 real singers from 89 to 95 % with a guitar 15 dB below them, and from 97.7 to 98.4 % without one. This changes story 2.1.
- Players keep the beat better than a singer, so the beats of a song that surely belongs to the take count more than those of the singing.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass, with OKR-6 at least passable
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
