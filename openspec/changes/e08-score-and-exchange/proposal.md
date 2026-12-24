## Why

BMAD epic E08, Score and exchange (`_bmad-output/initiative-voxharmony/tickets/epic-score-and-exchange/epic-score-and-exchange.md`). A singer reads the arrangement as a score with chord symbols and solfège, prints it, and takes the song to other programs with every part lined up.

## What Changes

- Score from notes and beats: values, rests, ties, bars
- Engraving on the screen and as PDF
- MusicXML and MIDI
- Time-stamped stems and the DAWproject file
- Export sheet with steps for five programs

## Capabilities

- `score`: E08-REQ-01, E08-REQ-02, E08-REQ-03, E08-REQ-04, E08-REQ-05
- `exchange`: E08-REQ-06, E08-REQ-07, E08-REQ-08, E08-REQ-09, E08-REQ-10, E08-REQ-11, E08-REQ-12

## Constitution check

- III: the files that tests write are checked and thrown away.
- VI: every format is written from one score in VoxCore.
- VIII: the music font is listed with its licence.

## Impact

- The score of the demo take matches its written melody, note for note.
- The MIDI file, the score and the project pass checks by programs the app does not use: mido, music21 and the published schemas.
- Stems, MIDI and score line up to within one tick.
