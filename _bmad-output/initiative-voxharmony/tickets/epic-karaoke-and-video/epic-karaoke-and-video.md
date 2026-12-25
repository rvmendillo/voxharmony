---
type: epic
title: "Karaoke and video"
parent: initiative-voxharmony
covers: ["CAP-13", "CAP-14"]
okrs: []
invariants: ["INV-2", "INV-3", "INV-5", "INV-10"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-multitrack"]
refined: true
risk: medium
---

# Karaoke and video

## Description

A singer sings to any song with lyrics, a pitch guide and points, films every part, and makes one video with the whole mix.

## Outcome

A singer makes a karaoke take or an a cappella video with several pictures of themselves, without any other app.

## Invariants

- **INV-2 — On the device:** The app shall make no network request.
- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Requirements

- **E11-REQ-01 — Songs:** WHEN the singer adds a sound file or a video, the app shall keep its sound in a list of songs until the singer deletes it.
- **E11-REQ-02 — Singer down:** WHERE a song differs between its sides, the app shall offer to turn down what stands in the middle, and shall keep the bass.
- **E11-REQ-03 — Lyrics in:** The app shall read lyrics from an LRC file, from a text file and from typed text.
- **E11-REQ-04 — Lyrics in time:** WHILE a song with timed lyrics plays, the app shall mark the line that is sung.
- **E11-REQ-05 — Pitch guide:** WHERE a song has a guide from a MIDI file or a take, the app shall show its notes and the pitch that is sung.
- **E11-REQ-06 — Points:** WHEN a song with a guide ends, the app shall show 0 to 100 points for the notes that were hit, in any octave.
- **E11-REQ-07 — A take from karaoke:** WHEN the singer stops, the app shall keep the voice as a take with the song as a track under it, to within 10 ms.
- **E11-REQ-08 — Film a part:** WHERE the singer turns the camera on, the app shall film while it records and keep the picture with the sound.
- **E11-REQ-09 — Grid:** WHEN the singer makes a video, the app shall show every filmed part that is heard, side by side and in time.
- **E11-REQ-10 — Shapes:** The app shall make videos that are upright, square or wide.
- **E11-REQ-11 — Mix as sound:** The sound of a video shall come from the same mixer as every export.
- **E11-REQ-12 — Words in the video:** WHERE a take has timed lyrics, the app shall offer to write them into the video.
- **E11-REQ-13 — Hear yourself:** WHERE wired headphones are plugged in, the app shall play the own voice back with the chosen effect while it records the voice without it.
- **E11-REQ-14 — No camera:** IF the camera is refused or stops, THEN the app shall say so and keep every recorded sound.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer sings karaoke and keeps the take | E11-REQ-01, E11-REQ-02, E11-REQ-03, E11-REQ-04, E11-REQ-05, E11-REQ-06, E11-REQ-07, E11-REQ-13 | INV-2, INV-3, INV-5, INV-10 | – |
| **S2** | A singer films every part and makes one video | E11-REQ-08, E11-REQ-09, E11-REQ-10, E11-REQ-11, E11-REQ-12, E11-REQ-14 | INV-2, INV-3, INV-5, INV-10 | – |

## Done when

- A karaoke take holds the voice, the song under it and the points.
- A video of two filmed parts shows both in their places at their times, with the mix as its sound.
- A clip that is moved, trimmed or split takes its picture along.

## Boundaries

- Non-goal: songs from streaming services, whose files are locked.
- Non-goal: cutting, filters and titles of a video editor.
- Non-goal: sharing with other singers inside the app.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
