## Why

BMAD epic E09, Multitrack (`_bmad-output/initiative-voxharmony/tickets/epic-multitrack/epic-multitrack.md`). A singer builds a song: more voices and imported sounds on their own tracks, clips to move, trim, split and fade, and new takes recorded over the music.

## What Changes

- Tracks and clips in the take document, with undo and redo
- Rendering clips into stems
- Timeline with gestures and buttons
- Track strips with effects
- Recording over the music with count-in, metronome and latency correction
- Loop

## Capabilities

- `multitrack`: E09-REQ-01, E09-REQ-02, E09-REQ-03, E09-REQ-04, E09-REQ-05, E09-REQ-06, E09-REQ-07, E09-REQ-08, E09-REQ-09, E09-REQ-10, E09-REQ-11, E09-REQ-12
- `overdub`: E09-REQ-13, E09-REQ-14, E09-REQ-15, E09-REQ-16, E09-REQ-17

## Constitution check

- II: a recording leaves the device only with the singer; no edit removes one.
- VI: clips become stems for the same mixer.
- VII: every edit has a button beside its gesture, for VoiceOver.

## Impact

- A song with eight tracks plays and exports as heard (INV-5), without clipping (INV-8).
- Every edit can be undone, and no edit changes a recording file (INV-10).
- An overdub of the metronome lands within 10 ms of it.
- A take made in an earlier build opens as a song with one track.
