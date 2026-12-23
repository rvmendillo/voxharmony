---
type: epic
title: "Studio hand-off"
parent: initiative-voxharmony
covers: ["CAP-10"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-10"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-chords", "epic-styles"]
refined: true
risk: medium
---

# Studio hand-off

## Description

A singer continues in BandLab, FL Studio, Sibelius, Pro Tools or Cubase: the voices, notes, chords and tempo arrive there lined up.

## Outcome

A singer opens a finished arrangement in the music program of their choice without rebuilding it.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Requirements

- **E08-REQ-01 — Choose the program:** The export sheet shall offer BandLab, FL Studio, Sibelius, Pro Tools and Cubase.
- **E08-REQ-02 — Lined-up stems:** The app shall start every exported stem at the first sample of the take, with the same length.
- **E08-REQ-03 — Time stamp:** The app shall write a broadcast time stamp into every WAV stem.
- **E08-REQ-04 — MIDI:** The MIDI file shall hold tempo, metre, key, chord names and one track for each voice.
- **E08-REQ-05 — Score:** The MusicXML file shall hold each voice as a staff with key, metre, chord symbols and solfège syllables.
- **E08-REQ-06 — Project:** The DAWproject file shall hold the stems, notes, tempo, metre, levels and pans.
- **E08-REQ-07 — Steps:** WHEN the singer picks a program, the app shall show how to open the files there.
- **E08-REQ-08 — No beat:** IF the take has no beat, THEN the MIDI file shall keep the notes at their sung times.
- **E08-REQ-09 — Long names:** IF a take name holds characters that a file system refuses, THEN the app shall replace those characters.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer opens the work in other music programs | E08-REQ-01, E08-REQ-02, E08-REQ-03, E08-REQ-04, E08-REQ-05, E08-REQ-06, E08-REQ-07, E08-REQ-08, E08-REQ-09 | INV-2, INV-5, INV-10 | – |

## Done when

- The MIDI file, the score and the project pass checks by programs the app does not use: mido, music21 and the published schemas.
- Each program gets the files it can open, with steps that name its own menus.
- Stems, MIDI and score line up to within one beat tick.

## Boundaries

- Non-goal: a multitrack editor inside the app.
- Non-goal: plug-ins that run inside other programs.
- Non-goal: file formats that only their own maker can write, such as .ptx, .flp, .cpr and .sib.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
