---
title: 'A singer takes the song to other programs'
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

**Traces:** E08-REQ-06, E08-REQ-07, E08-REQ-08, E08-REQ-09, E08-REQ-10, E08-REQ-11, E08-REQ-12, INV-2, INV-5, INV-10

**Problem:** A song that cannot leave the app, or be read by other singers, stays a sketch.

**Approach:** One score value gives the page, the PDF, MusicXML, MIDI and DAWproject. The layout is worked out in the core and only drawn by the app.

</frozen-after-approval>

## Implementation Notes

- Checked outside the app: music21 reads all 15 demo songs with the right notes, key, metre, syllables and full bars; mido reads the MIDI files; the DAWproject files pass both published schemas; ffprobe shows the time stamp of the stems.
- MIDI has a tempo for every beat, so the notes stay within 20 ms of the stems although singers breathe. A pickup gets bars before bar one.
- Not tried in Sibelius, Cubase, FL Studio, Pro Tools or BandLab themselves. The checklist asks for that.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
