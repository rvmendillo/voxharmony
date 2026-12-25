## Why

BMAD epic E04, Chords (`_bmad-output/initiative-voxharmony/tickets/epic-chords/epic-chords.md`). A singer sees chords for the melody alone, corrects them, or takes them from a recording that has chords in it. The harmony follows the chords.

## What Changes

- Chord inference from the melody with three proposals
- Chord lane and chord editing
- Chord-aware planning
- Chords from an imported song
- Alignment and nudge

## Capabilities

- `chords`: E04-REQ-01, E04-REQ-02, E04-REQ-03, E04-REQ-04, E04-REQ-05, E04-REQ-06, E04-REQ-07, E04-REQ-08, E04-REQ-09, E04-REQ-10, E04-REQ-11, E04-REQ-12, E04-REQ-13

## Constitution check

- V: chords are estimates with three proposals, and any chord can be replaced.
- II: the imported song stays in the take folder and leaves it with the take.
- III: songs in tests are synthetic.

## Impact

- OKR-6 is at least passable on public-domain songs in core tests.
- Changing one chord changes the harmony under it and nothing else.
- A song with the same vocal lines up within 50 ms without help.
- Chosen chords survive a restart and a new analysis (INV-6).
