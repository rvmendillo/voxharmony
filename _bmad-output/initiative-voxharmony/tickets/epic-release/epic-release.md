---
type: epic
title: "Release 1.0"
parent: initiative-voxharmony
covers: ["CAP-8"]
okrs: []
invariants: ["INV-2", "INV-3"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-styles", "epic-effects", "epic-studio-handoff"]
refined: true
risk: low
---

# Release 1.0

## Description

The app works on every iPhone and iPad size, with VoiceOver and large text, and comes with a guide. Version 1.0.0 is published as an IPA.

## Outcome

A singer uses every feature on any supported iPhone or iPad, with or without sight of the screen.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.

## Requirements

- **E06-REQ-01 — Wide screens:** WHILE the window is at least 700 points wide, the app shall show the takes beside the Studio.
- **E06-REQ-02 — Landscape:** WHILE an iPhone is in landscape, the Studio shall show the note view beside the controls.
- **E06-REQ-03 — VoiceOver:** The app shall give every control a spoken name with its value.
- **E06-REQ-04 — Large text:** WHILE the largest text size is set, the app shall show every label in full.
- **E06-REQ-05 — About:** The About screen shall show the version, the privacy promise and every licence.
- **E06-REQ-06 — Guide:** The app shall show its user guide without a network connection.
- **E06-REQ-07 — Release:** WHEN a push raises the app version, the pipeline shall publish a release with the IPA of that version.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer uses the finished app on any iPhone or iPad | E06-REQ-01, E06-REQ-02, E06-REQ-03, E06-REQ-04, E06-REQ-05, E06-REQ-06, E06-REQ-07 | INV-2, INV-3 | – |

## Done when

- Screenshots of every screen on iPhone and iPad, portrait and landscape, match DESIGN.md and EXPERIENCE.md.
- The accessibility audit of Xcode passes on every screen.
- Version 1.0.0 is published with its IPA, notes and guide.
- The owner has the final listening checklist.

## Boundaries

- Non-goal: signing, TestFlight and the App Store.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
