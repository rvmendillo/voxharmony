---
title: 'A singer gives the voices effects'
type: feature
ticket: 2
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

**Traces:** E07-REQ-07, E07-REQ-08, E07-REQ-09, E07-REQ-10, E07-REQ-11, INV-1, INV-5, INV-8, INV-10

**Problem:** A dry phone recording sounds unfinished next to what people know from other singing apps.

**Approach:** Twelve presets made from a few small parts (filters, compressor, tape, pipe, doubler, echo, room, noise) in the mixer that preview and export share. One for the lead, one for all harmonies, each with an amount and, where there is a room, a size.

</frozen-after-approval>

## Implementation Notes

- Levels inside an effect are measured from the loudness of the take. A recording that is 20 dB quieter gets the same sound, 20 dB quieter. A test proves it.
- The lead passes its effect before its level, so its fader stays a fader (AD-12 changed).
- Presets were levelled on the demo voice and on four real singers: each is within 1.5 dB of the plain voice.
- The first version clicked: an effect that starts in the middle of a note sent that hard edge back with its first echo. What is kept for echoes now fades in. My first test listened for only 50 ms and missed the echo after 180 ms, so it now listens for half a second. Without the fade it reports 12 clicks.
- Rooms and echoes ring on after the last note, in the preview and in the export. Stems leave without effects, so that another program can add its own.
- Deep Voice and Bright Voice need the voice to be sung again, so their amount moves in steps of 5 %.
- Both effect slots together take less than 1 % of the time that they play.

## Plan Change Log

## Review Triage Log

**2026-12-24, `bmad-review` of E02, E03 and E07 together** (adversarial 43, edge cases 36, verification gaps 45 findings, with much overlap). Outcome in `reviews/review-e02-e03-e07.md`; what waits is in `deferred-work.md`.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
- Presets rendered with `voxcli effects` and measured for level, tail and clicks
