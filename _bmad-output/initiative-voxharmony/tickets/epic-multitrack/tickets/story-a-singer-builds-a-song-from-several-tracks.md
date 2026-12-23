---
id: 1
type: story
title: "A singer builds a song from several tracks"
parent: epic-multitrack
covers: ["E09-REQ-01", "E09-REQ-02", "E09-REQ-03", "E09-REQ-04", "E09-REQ-05", "E09-REQ-06", "E09-REQ-07", "E09-REQ-08", "E09-REQ-09", "E09-REQ-10", "E09-REQ-11", "E09-REQ-12"]
okrs: []
invariants: ["INV-3", "INV-5", "INV-8", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["5.2"]
refined: true
hitl: false
risk: high
---

# A singer builds a song from several tracks

## Description

The Studio grows a timeline with tracks and clips. The singer adds voices and sounds, arranges them, undoes mistakes and mixes everything.

## Requirements

- **E09-REQ-01 — Tracks:** A song shall hold at least eight added tracks beside the lead with its harmonies.
- **E09-REQ-02 — Add a sound:** WHEN the singer imports a file into a song, the app shall add a track with that sound at the playhead.
- **E09-REQ-03 — Move:** WHEN the singer drags a clip, the app shall move that clip along the timeline.
- **E09-REQ-04 — Snap:** WHILE Snap is on, the app shall place a moved clip on the nearest beat.
- **E09-REQ-05 — Trim:** WHEN the singer drags an edge of a clip, the app shall change where the clip starts or ends.
- **E09-REQ-06 — Split:** WHEN the singer splits a clip at the playhead, the app shall make two clips that sound like the one before.
- **E09-REQ-07 — Copy and remove:** WHEN the singer duplicates or removes a clip, the app shall leave its recording in place.
- **E09-REQ-08 — Fades:** The app shall fade each edge of a clip over the time the singer sets, from 5 ms up.
- **E09-REQ-09 — Undo:** WHEN the singer taps Undo, the app shall restore the song as it was before the last change.
- **E09-REQ-10 — Track strip:** The app shall give every track a level, a pan, mute, solo and an effect.
- **E09-REQ-11 — Loop:** WHILE Loop is on, the app shall repeat the chosen bars without a gap.
- **E09-REQ-12 — Any voice leads:** WHEN the singer chooses a voice track as the lead, the app shall make the harmonies from that track.

## Invariants & Boundaries

- Binding invariants: `INV-3` (nothing lost), `INV-5` (heard is exported), `INV-8` (no clipping), `INV-10` (original kept)
- Must not change: Takes with one track look and sound as before.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E09-REQ-01, E09-REQ-10 | Eight tracks with their own strips | Each is heard with its settings | Core test |
| E09-REQ-02 | Import at a playhead of 2 s | A clip that starts at 2 s | Core test and app test |
| E09-REQ-03, E09-REQ-04 | Drag a clip by 0.6 s at 120 beats per minute | 0.6 s without Snap, 0.5 s with Snap | Core test and UI test |
| E09-REQ-05 | Trim 1 s from the start | The rest stays at its time | Core test |
| E09-REQ-06 | Split in the middle of a tone | Equal samples before and after | Core test |
| E09-REQ-07 | Remove the last clip of a recording | The file is still there; Undo brings the clip back | Core test |
| E09-REQ-08 | Fades of 0 and 200 ms | No click; a straight fade over 200 ms | Core test |
| E09-REQ-09 | Twenty different edits | Twenty undos give the first song, twenty redos the last | Core test |
| E09-REQ-11 | Loop two bars | The join is sample-exact | Core test |
| E09-REQ-12 | Choose the second voice as the lead | Its notes are harmonised | Core test |

Verify: Build a song from the demo take and two imported sounds, move and split a clip, undo it, and export: the file matches the preview.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-multitrack/epic-multitrack.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#timeline
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-5, AD-6, AD-15, AD-16, AD-17)
