---
id: 1
type: story
title: "A singer sings karaoke and keeps the take"
parent: epic-karaoke-and-video
covers: ["E11-REQ-01", "E11-REQ-02", "E11-REQ-03", "E11-REQ-04", "E11-REQ-05", "E11-REQ-06", "E11-REQ-07", "E11-REQ-13"]
okrs: []
invariants: ["INV-2", "INV-3", "INV-5", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["9.2"]
refined: true
hitl: false
risk: medium
---

# A singer sings karaoke and keeps the take

## Description

A list of songs, the singer turned down, lyrics with times, a pitch guide with points, the own voice in wired headphones, and a take with the song under it.

## Requirements

- **E11-REQ-01 — Songs:** WHEN the singer adds a sound file or a video, the app shall keep its sound in a list of songs until the singer deletes it.
- **E11-REQ-02 — Singer down:** WHERE a song differs between its sides, the app shall offer to turn down what stands in the middle, and shall keep the bass.
- **E11-REQ-03 — Lyrics in:** The app shall read lyrics from an LRC file, from a text file and from typed text.
- **E11-REQ-04 — Lyrics in time:** WHILE a song with timed lyrics plays, the app shall mark the line that is sung.
- **E11-REQ-05 — Pitch guide:** WHERE a song has a guide from a MIDI file or a take, the app shall show its notes and the pitch that is sung.
- **E11-REQ-06 — Points:** WHEN a song with a guide ends, the app shall show 0 to 100 points for the notes that were hit, in any octave.
- **E11-REQ-07 — A take from karaoke:** WHEN the singer stops, the app shall keep the voice as a take with the song as a track under it, to within 10 ms.
- **E11-REQ-13 — Hear yourself:** WHERE wired headphones are plugged in, the app shall play the own voice back with the chosen effect while it records the voice without it.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-3` (nothing lost), `INV-5` (heard is exported), `INV-10` (original kept)
- Must not change: Recording a part over the music.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E11-REQ-01 | Add a stereo song and restart | It is in the list with its length | App test |
| E11-REQ-02 | A voice in the middle, a bass in the middle, an instrument on one side | The voice falls by 26 dB, the others stay | Core test |
| E11-REQ-03 | An LRC file with repeats, an offset and word times | The lines in order at their times | Core test |
| E11-REQ-04 | Three lines with times | The right line at every time | Core test and UI test |
| E11-REQ-05 | A MIDI file with chords and a named melody | The melody as the guide | Core test |
| E11-REQ-06 | The right notes, an octave lower, a tone beside, and silence | 100, 100, 0 and 0 points | Core test |
| E11-REQ-07 | Sing to a song until it ends | A take with the song at the place where it was heard | Core test and app test; the real path is on the listening checklist |
| E11-REQ-13 | Room, hall and echo | The take starts with the same effect | App test; the sound is on the listening checklist |

Verify: Sing to an instrumental with headphones: words light up in time, points appear, and in the Studio voice and song are together.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-karaoke-and-video/epic-karaoke-and-video.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#karaoke
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-10, AD-16, AD-18)
