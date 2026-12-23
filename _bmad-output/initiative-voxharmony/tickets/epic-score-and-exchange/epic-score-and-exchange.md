---
type: epic
title: "Score and exchange"
parent: initiative-voxharmony
covers: ["CAP-10"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-10"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-chords", "epic-beats-and-instruments"]
refined: true
risk: medium
---

# Score and exchange

## Description

A singer reads the arrangement as a score with chord symbols and solfège, prints it, and takes the song to other programs with every part lined up.

## Outcome

A singer hands a choir a readable score, or opens the song in BandLab, FL Studio, Sibelius, Pro Tools or Cubase.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Requirements

- **E08-REQ-01 — Staves:** The score shall show the lead and every harmony voice on its own staff with clef, key and metre.
- **E08-REQ-02 — Note values:** The score shall round the sung notes to the beat, down to sixteenths.
- **E08-REQ-03 — Chords and syllables:** The score shall print chord symbols above the lead with solfège syllables below each staff.
- **E08-REQ-04 — Follow:** WHILE the song plays, the score shall mark the bar that sounds.
- **E08-REQ-05 — PDF:** WHEN the singer shares the score, the app shall write it as a PDF file.
- **E08-REQ-06 — MusicXML:** The MusicXML file shall hold each staff with key, metre, chord symbols and solfège syllables.
- **E08-REQ-07 — MIDI:** The MIDI file shall hold tempo, metre, key, chord names and one track for each part.
- **E08-REQ-08 — Lined-up stems:** The app shall start every exported stem at the start of the song, with the same length and a time stamp.
- **E08-REQ-09 — Project:** The DAWproject file shall hold the stems, notes, tempo, metre, levels and pans.
- **E08-REQ-10 — Steps:** WHEN the singer picks a program, the app shall show which files it opens and how.
- **E08-REQ-11 — No beat:** IF the song has no beat, THEN the MIDI file shall keep the notes at their sung times.
- **E08-REQ-12 — Safe names:** IF a song name holds characters that a file system refuses, THEN the app shall replace those characters.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer reads the arrangement as a score | E08-REQ-01, E08-REQ-02, E08-REQ-03, E08-REQ-04, E08-REQ-05 | INV-2, INV-5, INV-10 | – |
| **S2** | A singer takes the song to other programs | E08-REQ-06, E08-REQ-07, E08-REQ-08, E08-REQ-09, E08-REQ-10, E08-REQ-11, E08-REQ-12 | INV-2, INV-5, INV-10 | – |

## Done when

- The score of the demo take matches its written melody, note for note.
- The MIDI file, the score and the project pass checks by programs the app does not use: mido, music21 and the published schemas.
- Stems, MIDI and score line up to within one tick.

## Boundaries

- Non-goal: engraving every kind of music; one voice per staff is enough here.
- Non-goal: file formats that only their own maker can write, such as .ptx, .flp, .cpr and .sib.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
