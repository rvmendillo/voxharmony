---
id: 2
type: story
title: "A singer takes the song to other programs"
parent: epic-score-and-exchange
covers: ["E08-REQ-06", "E08-REQ-07", "E08-REQ-08", "E08-REQ-09", "E08-REQ-10", "E08-REQ-11", "E08-REQ-12"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer takes the song to other programs

## Description

The export sheet writes MusicXML, MIDI, stems and a DAWproject file, and tells which program opens what.

## Requirements

- **E08-REQ-06 — MusicXML:** The MusicXML file shall hold each staff with key, metre, chord symbols and solfège syllables.
- **E08-REQ-07 — MIDI:** The MIDI file shall hold tempo, metre, key, chord names and one track for each part.
- **E08-REQ-08 — Lined-up stems:** The app shall start every exported stem at the start of the song, with the same length and a time stamp.
- **E08-REQ-09 — Project:** The DAWproject file shall hold the stems, notes, tempo, metre, levels and pans.
- **E08-REQ-10 — Steps:** WHEN the singer picks a program, the app shall show which files it opens and how.
- **E08-REQ-11 — No beat:** IF the song has no beat, THEN the MIDI file shall keep the notes at their sung times.
- **E08-REQ-12 — Safe names:** IF a song name holds characters that a file system refuses, THEN the app shall replace those characters.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-5` (heard is exported), `INV-10` (original kept)
- Must not change: The plain M4A, WAV and stem exports.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E08-REQ-06 | The demo song | The right pitches and lengths per staff, chord symbols, syllables | Core test; music21 and the MusicXML schema |
| E08-REQ-07 | The demo song | Tempo, metre, key, chord markers and one track per part | Core test; mido |
| E08-REQ-08 | A song with four parts | Same length, same start, a readable time stamp | Core test; ffprobe |
| E08-REQ-09 | The demo song | Valid against Project.xsd, with every stem inside | Core test; xmllint |
| E08-REQ-10 | The export sheet | BandLab, FL Studio, Sibelius, Pro Tools and Cubase, each with files and steps | Screenshot |
| E08-REQ-11 | A song without a beat | Note starts within 5 ms of the sung times | Core test |
| E08-REQ-12 | A song named "Ooh / Aah: 1?" | Files with safe names | Core test |

Verify: Export the demo song. Open the MIDI file with mido, the score with music21 and check the project against its schema.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-score-and-exchange/epic-score-and-exchange.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-11, AD-14)
