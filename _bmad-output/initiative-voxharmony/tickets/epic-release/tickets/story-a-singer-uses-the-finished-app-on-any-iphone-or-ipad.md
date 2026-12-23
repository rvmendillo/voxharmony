---
id: 1
type: story
title: "A singer uses the finished app on any iPhone or iPad"
parent: epic-release
covers: ["E06-REQ-01", "E06-REQ-02", "E06-REQ-03", "E06-REQ-04", "E06-REQ-05", "E06-REQ-06", "E06-REQ-07"]
okrs: []
invariants: ["INV-2", "INV-3"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["5.2"]
refined: true
hitl: false
risk: low
---

# A singer uses the finished app on any iPhone or iPad

## Description

Every screen adapts to iPhone and iPad, speaks through VoiceOver and grows with the text size. A guide explains the app, and version 1.0.0 is published.

## Requirements

- **E06-REQ-01 — Wide screens:** WHILE the window is at least 700 points wide, the app shall show the takes beside the Studio.
- **E06-REQ-02 — Landscape:** WHILE an iPhone is in landscape, the Studio shall show the note view beside the controls.
- **E06-REQ-03 — VoiceOver:** The app shall give every control a spoken name with its value.
- **E06-REQ-04 — Large text:** WHILE the largest text size is set, the app shall show every label in full.
- **E06-REQ-05 — About:** The About screen shall show the version, the privacy promise and every licence.
- **E06-REQ-06 — Guide:** The app shall show its user guide without a network connection.
- **E06-REQ-07 — Release:** WHEN a push raises the app version, the pipeline shall publish a release with the IPA of that version.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-3` (nothing lost)
- Must not change: Every take made with an earlier test build.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E06-REQ-01, E06-REQ-02 | iPhone and iPad, both orientations | Two columns where there is room | Screenshots in CI |
| E06-REQ-03 | Every screen | No unnamed control | Accessibility audit in a UI test |
| E06-REQ-04 | Largest accessibility text size | No cut label | Accessibility audit and screenshots |
| E06-REQ-05, E06-REQ-06 | About and guide in flight mode | Version, promise, licences and guide shown | UI test |
| E06-REQ-07 | A push with version 1.0.0 | A release with the IPA | CI run |

Verify: Look through the CI screenshots for iPhone and iPad in both orientations, and read the release page.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-release/epic-release.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#accessibility-floor
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#information-architecture
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-10, AD-11)
