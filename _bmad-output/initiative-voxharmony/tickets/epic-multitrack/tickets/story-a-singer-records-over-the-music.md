---
id: 2
type: story
title: "A singer records over the music"
parent: epic-multitrack
covers: ["E09-REQ-13", "E09-REQ-14", "E09-REQ-15", "E09-REQ-16", "E09-REQ-17"]
okrs: []
invariants: ["INV-3", "INV-5", "INV-8", "INV-10"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: high
---

# A singer records over the music

## Description

The singer hears the song in headphones, gets a count-in and records a new track that lands in time.

## Requirements

- **E09-REQ-13 — Record over the music:** WHILE the singer records in a song, the app shall play the other tracks.
- **E09-REQ-14 — In time:** The app shall place a new recording within 10 ms of the music it was sung to.
- **E09-REQ-15 — Count-in:** WHEN a recording in a song starts, the app shall count in one bar at the tempo of the song.
- **E09-REQ-16 — Metronome:** WHILE the metronome is on, the app shall click on every beat, with an accent on the first of each bar.
- **E09-REQ-17 — Headphones:** IF the music would play through the speaker during a recording, THEN the app shall advise headphones.

## Invariants & Boundaries

- Binding invariants: `INV-3` (nothing lost), `INV-5` (heard is exported), `INV-8` (no clipping), `INV-10` (original kept)
- Must not change: Recording a first take without music.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E09-REQ-13, E09-REQ-14 | A microphone that hears the click with a known delay | The recording is placed within 10 ms | App test; the real path is on the listening checklist |
| E09-REQ-15 | Record at 90 beats per minute in 3/4 | Three clicks, then the recording starts | Core test |
| E09-REQ-16 | Two bars of 4/4 | Eight clicks on the beats, two accents | Core test |
| E09-REQ-17 | Speaker and headphone routes | Advice only for the speaker | App test |

Verify: In the simulator with the demo microphone, record over a click: the clicks in the recording and in the song line up.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-multitrack/epic-multitrack.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#timeline
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#state-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-2, AD-5, AD-15)
