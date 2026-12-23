---
title: 'A singer keeps takes in the app'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: '8dabeefd461cb9856072ddf9aa4ad04f113f0bfa'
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

**Traces:** E01-REQ-01, E01-REQ-02, E01-REQ-03, E01-REQ-04, E01-REQ-05, E01-REQ-06, E01-REQ-07, E01-REQ-08, E01-REQ-09, E01-REQ-10, E01-REQ-11, E01-REQ-12, E01-REQ-13, INV-2, INV-3, INV-9

**Problem:** This repository has a plan but no app. Version 0.3.0 lives elsewhere, keeps one recording at a time in view, and its older recordings pile up unseen in the app folder.

**Approach:** Build the first installable app from this repository: a tested core package with the shared audio types, a take library that also lists what 0.3.0 left, a recorder, an importer, a player, two branded screens, and a pipeline that tests everything and publishes a checked, unsigned IPA.

</frozen-after-approval>

## Implementation Notes

- Route: this session builds the story itself. It holds the research on the old app and the reusable core, which a fresh builder would have to repeat. Review stays with a fresh subagent.

## Plan Change Log

## Review Triage Log

## Verification

**Commands:**
- `scripts/check.sh` -- expected: core tests, repository checks, ticket trace and spec validation all pass
- CI run on the pushed branch -- expected: core job and app job green, IPA artifact present

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
