# Deferred work

## Deferred from: review of E11 and the chords on the beat (2026-12-25)

- Overdub: a film or a part whose recording the app could not finish, because it was closed by force, stays in the folder without a track.
- USB sound: iOS does not tell headphones from a speaker, so the app only warns.

## Deferred from: review of E04, E05, E09, E10, E08 and E06 (2026-12-24)

- E09-REQ-06: a split inside a long fade changes that fade. A clip needs to know which part of a fade it holds.
- E05-REQ-12: with a lead below G3, some bass notes are less than eight semitones below it. Needs the ears of a low singer.
- E05-REQ-13: the group does not sing the seventh of a seventh chord.
- E04-REQ-01: the three progressions are sorted by their path, not by the confidence that is shown.
- E08: a song without a sung melody has no MIDI and no DAWproject. Files are not checked with mido, music21 and the schemas in CI.
- E06-REQ-03 and 04: the accessibility audit of Xcode on every screen, and labels that are cut at the largest text (chord lane, track names, beat rows).
- E06-REQ-01 and 02: the wide layouts go by size class, and CI has no Pro Max.
- Overdub: discard and sing again without leaving the screen.
- Clip files that nothing uses any longer stay on the device until the take is deleted.
- Tests without a proof yet: tracks in the preview and the export with eight tracks, effects of single tracks, rooms over the seam of a loop, stereo clips, a call during an overdub, the headphone advice.

## Deferred from: review of E02, E03 and E07 (2026-12-24)

- Large text and the accessibility audit on every screen: E06, whose stories cover both.
- Swift 6 concurrency checks for the app target: E06. The core has them already.
- Mains hum in the pauses of a take can be read as a low note. Needs recordings with hum.
- Measuring scripts for real songs and singers live outside the repository, because their data does. A results file with checksums would show when a table changed without a new measurement.
- Time limits for the first harmony are measured against the machine. The listening checklist asks for the seconds on a phone.
