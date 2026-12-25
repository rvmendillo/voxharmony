---
title: 'A singer films every part and makes one video'
type: feature
ticket: 2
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

**Traces:** E11-REQ-08, E11-REQ-09, E11-REQ-10, E11-REQ-11, E11-REQ-12, E11-REQ-14, INV-2, INV-3, INV-5, INV-10

**Problem:** An a cappella video shows every part side by side. Until now that took a second app, and the sound had to be lined up by hand.

**Approach:** A film belongs to its clip and holds the second at which the first sample was sung. One painter draws all parts and the words, and the sound is the exported mix.

</frozen-after-approval>

## Implementation Notes

- The camera films without sound. Both the first picture and the first sample carry a time of the same clock.
- The pictures are turned while they are filmed, by the horizon, so no film needs a note about its direction.
- At most nine parts: more can neither be told apart on a phone nor decoded at once.
- Muted parts are not seen, which is also how a singer leaves one out.
- The app plays the finished film. A live preview of all parts would need as many decoders as the export, together with the audio engine.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: all six parts pass
- CI run on the pushed branch -- expected: every job green

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
