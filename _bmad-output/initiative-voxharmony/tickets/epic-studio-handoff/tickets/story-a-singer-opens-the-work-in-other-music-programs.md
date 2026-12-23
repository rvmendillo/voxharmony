---
id: 1
type: story
title: "A singer opens the work in other music programs"
parent: epic-studio-handoff
covers: ["E08-REQ-01", "E08-REQ-02", "E08-REQ-03", "E08-REQ-04", "E08-REQ-05", "E08-REQ-06", "E08-REQ-07", "E08-REQ-08", "E08-REQ-09"]
okrs: []
invariants: ["INV-2", "INV-5", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["5.2"]
refined: true
hitl: false
risk: medium
---

# A singer opens the work in other music programs

## Description

The export sheet names five programs and gives each one the files it opens: stems, MIDI, a score or a whole project, with short steps.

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

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-5` (heard is exported), `INV-10` (original kept)
- Must not change: The plain M4A, WAV and stem exports.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E08-REQ-01, E08-REQ-07 | The export sheet | Five programs, each with its files and steps | Screenshot and UI test |
| E08-REQ-02, E08-REQ-03 | Stems of a style with two voices | Same length, same start, a readable time stamp | Core test; ffprobe |
| E08-REQ-04 | The demo take with chords | Tempo, metre, key, chord markers and one track per voice | Core test; mido |
| E08-REQ-05 | The demo take with chords | The right pitches and lengths per staff, chord symbols, syllables | Core test; music21 and the MusicXML schema |
| E08-REQ-06 | The demo take with chords | Valid against Project.xsd, with every stem inside | Core test; xmllint |
| E08-REQ-08 | A take without a beat | Note starts within 5 ms of the sung times | Core test |
| E08-REQ-09 | A take named "Ooh / Aah: 1?" | Files with safe names | Core test |

Verify: Export the demo take for each program. Open the MIDI file with mido, the score with music21 and check the project against its schema.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-studio-handoff/epic-studio-handoff.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-11, AD-14)
