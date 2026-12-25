---
id: 2
type: story
title: "A singer films every part and makes one video"
parent: epic-karaoke-and-video
covers: ["E11-REQ-08", "E11-REQ-09", "E11-REQ-10", "E11-REQ-11", "E11-REQ-12", "E11-REQ-14"]
okrs: []
invariants: ["INV-2", "INV-3", "INV-5", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer films every part and makes one video

## Description

The camera beside every recorder, films that stay with their clips, and a video of all parts with the mix and the words.

## Requirements

- **E11-REQ-08 — Film a part:** WHERE the singer turns the camera on, the app shall film while it records and keep the picture with the sound.
- **E11-REQ-09 — Grid:** WHEN the singer makes a video, the app shall show every filmed part that is heard, side by side and in time.
- **E11-REQ-10 — Shapes:** The app shall make videos that are upright, square or wide.
- **E11-REQ-11 — Mix as sound:** The sound of a video shall come from the same mixer as every export.
- **E11-REQ-12 — Words in the video:** WHERE a take has timed lyrics, the app shall offer to write them into the video.
- **E11-REQ-14 — No camera:** IF the camera is refused or stops, THEN the app shall say so and keep every recorded sound.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-3` (nothing lost), `INV-5` (heard is exported), `INV-10` (original kept)
- Must not change: Recording without a camera.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E11-REQ-08 | Move, trim, split and copy a filmed clip | The picture stays with the sound | Core test |
| E11-REQ-09, E11-REQ-11 | A red film from the start and a green one after a second | Each in its place at its time, with one sound track | App test |
| E11-REQ-10 | One to nine parts in three shapes | No gap, no overlap, no distortion | Core test |
| E11-REQ-12 | A line that begins after half a second | It is on the picture from then on | App test |
| E11-REQ-14 | A refused camera | An explanation with a way to Settings | UI test |

Verify: Film a melody, film a second part to it, and make an upright video: both pictures move with their voices.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-karaoke-and-video/epic-karaoke-and-video.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#video
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-10, AD-16, AD-18)
