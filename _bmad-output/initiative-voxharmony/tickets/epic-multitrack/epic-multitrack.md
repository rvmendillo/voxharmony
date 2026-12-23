---
type: epic
title: "Multitrack"
parent: initiative-voxharmony
covers: ["CAP-11"]
okrs: []
invariants: ["INV-3", "INV-5", "INV-8", "INV-10"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-styles", "epic-effects"]
refined: true
risk: high
---

# Multitrack

## Description

A singer builds a song: more voices and imported sounds on their own tracks, clips to move, trim, split and fade, and new takes recorded over the music.

## Outcome

A singer finishes a whole song on the phone, with their harmonies in the middle of it.

## Invariants

- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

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
- **E09-REQ-13 — Record over the music:** WHILE the singer records in a song, the app shall play the other tracks.
- **E09-REQ-14 — In time:** The app shall place a new recording within 10 ms of the music it was sung to.
- **E09-REQ-15 — Count-in:** WHEN a recording in a song starts, the app shall count in one bar at the tempo of the song.
- **E09-REQ-16 — Metronome:** WHILE the metronome is on, the app shall click on every beat, with an accent on the first of each bar.
- **E09-REQ-17 — Headphones:** IF the music would play through the speaker during a recording, THEN the app shall advise headphones.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer builds a song from several tracks | E09-REQ-01, E09-REQ-02, E09-REQ-03, E09-REQ-04, E09-REQ-05, E09-REQ-06, E09-REQ-07, E09-REQ-08, E09-REQ-09, E09-REQ-10, E09-REQ-11, E09-REQ-12 | INV-3, INV-5, INV-8, INV-10 | – |
| **S2** | A singer records over the music | E09-REQ-13, E09-REQ-14, E09-REQ-15, E09-REQ-16, E09-REQ-17 | INV-3, INV-5, INV-8, INV-10 | – |

## Done when

- A song with eight tracks plays and exports as heard (INV-5), without clipping (INV-8).
- Every edit can be undone, and no edit changes a recording file (INV-10).
- An overdub of the metronome lands within 10 ms of it.
- A take made in an earlier build opens as a song with one track.

## Boundaries

- Non-goal: hosting plug-ins of other makers.
- Non-goal: video, sharing in a community and working together online.
- Touch point: the mixer and the effects — each track is one more channel (AD-6, AD-12).

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
