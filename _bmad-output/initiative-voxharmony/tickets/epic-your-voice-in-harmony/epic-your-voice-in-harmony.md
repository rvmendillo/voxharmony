---
type: epic
title: "Your voice in harmony"
parent: initiative-voxharmony
covers: ["CAP-3", "CAP-4", "CAP-5"]
okrs: ["OKR-1", "OKR-2", "OKR-3", "OKR-7"]
invariants: ["INV-1", "INV-4", "INV-5", "INV-7", "INV-8"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
after: ["epic-listening"]
refined: true
risk: high
---

# Your voice in harmony

## Description

A singer hears the melody with harmonies in their own voice, balances the voices and shares the result.

## Outcome

A singer hears mi–re–do answered by sol–fa–mi above and do–la–sol below in a voice that is still their own.

## OKRs

| ID | Measure | Baseline | Passable | Good | Excellent | How Measured | Owning Stories |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OKR-1 | Vowel colour kept: largest move of the first two formants, −12 to +12 semitones | 15 to 54 % | 10 % | 8 % | 4 % | Core test on synthetic vowels against the same voice singing the target pitch; repeated with Praat | S1 |
| OKR-2 | In time: delay behind the lead with humanising off | not compensated | 2 ms | 1 ms | 0.2 ms | Core test by cross-correlation | S1 |
| OKR-3 | In tune: distance from the planned pitch | one step per 46 ms | 10 cents | 5 cents | 2 cents | Core test with a separate pitch reader | S1 |
| OKR-7 | Short wait: from the end of a 60-second take to the first harmony | not measured | 20 s | 10 s | 5 s | Timed simulator test, then the owner's phone | S1 |

## Invariants

- **INV-1 — Own voice:** The app shall build every harmony voice from the singer's own take.
- **INV-4 — One choice per note:** The harmony planner shall choose each harmony pitch once per sung note.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-7 — Signature rule:** The harmony planner shall answer mi–re–do with sol–fa–mi above and do–la–sol below in every major key.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.

## Requirements

- **E03-REQ-01 — Style:** WHEN the singer taps a style, the app shall play the take with the voices of that style.
- **E03-REQ-02 — Signature rule:** WHEN mi–re–do is sung in a major key, Pop + Pentatonic shall answer sol–fa–mi above with do–la–sol below.
- **E03-REQ-03 — First styles:** The app shall offer Pop + Pentatonic, Pop Solfège and Pentatonic Stack.
- **E03-REQ-04 (OKR-1) — Vowel colour:** WHEN a voice is shifted by up to 12 semitones, the shifter shall keep the first two formants within 10 %.
- **E03-REQ-05 (OKR-2) — Timing:** WHILE humanising is off, the shifter shall keep each voice within 2 ms of the lead.
- **E03-REQ-06 (OKR-3) — Tuning:** The shifter shall keep each voice within 10 cents of its planned pitch.
- **E03-REQ-07 — Glide:** WHEN the planned interval changes, the shifter shall glide to the new interval within 60 ms.
- **E03-REQ-08 — Sounds without pitch:** WHILE a sound has no clear pitch, the shifter shall copy that sound unshifted at half level or less.
- **E03-REQ-09 — Humanising:** The renderer shall vary each voice by at most 15 ms in time with at most 8 cents in pitch.
- **E03-REQ-10 — Same every time:** WHEN a take is opened again, the app shall render the same voices from the same seed.
- **E03-REQ-11 — Singable range:** IF a planned note lies outside C2 to C6, THEN the planner shall move that note by an octave.
- **E03-REQ-12 (OKR-7) — Render time:** WHEN the singer taps a style on a 60-second take, the app shall play its voices within 10 seconds.
- **E03-REQ-13 — Voice strip:** WHILE the take plays, the app shall apply level, pan, mute and solo changes within 100 ms.
- **E03-REQ-14 — Heard is exported:** WHEN the singer exports a mix, the app shall write the samples that the preview plays.
- **E03-REQ-15 — Formats:** The app shall export a mix as M4A or as WAV.
- **E03-REQ-16 — Stems:** WHEN the singer exports stems, the app shall write one WAV file for the lead and for each voice.
- **E03-REQ-17 — Level:** The mixer shall keep every output sample at or below −1 dBFS.
- **E03-REQ-18 — No space:** IF an export cannot be written, THEN the app shall remove the partial file before naming the cause.

## Story Coverage Matrix

| Story | Chunky Vertical Slice | Requirements Covered | Binding Invariants | OKRs Moved |
| --- | --- | --- | --- | --- |
| **S1** | A singer hears harmonies in their own voice | E03-REQ-01, E03-REQ-02, E03-REQ-03, E03-REQ-04, E03-REQ-05, E03-REQ-06, E03-REQ-07, E03-REQ-08, E03-REQ-09, E03-REQ-10, E03-REQ-11, E03-REQ-12 | INV-1, INV-4, INV-5, INV-7, INV-8 | OKR-1, OKR-2, OKR-3, OKR-7 |
| **S2** | A singer balances the voices and shares the result | E03-REQ-13, E03-REQ-14, E03-REQ-15, E03-REQ-16, E03-REQ-17, E03-REQ-18 | INV-1, INV-4, INV-5, INV-7, INV-8 | – |

## Done when

- OKR-1, OKR-2 and OKR-3 are at least passable, in core tests and measured again with Praat and librosa.
- The signature rule holds in 12 major keys (INV-7).
- An exported WAV equals the preview, sample for sample (INV-5), and never passes −1 dBFS (INV-8).
- The owner has the listening checklist for this build.

## Boundaries

- Non-goal: chords and jazz; those are epic-chords and epic-styles.
- Touch point: the planner output — epic-chords and epic-styles add rules, never a second renderer (AD-4); owner: epic-your-voice-in-harmony.

## References

- parent — _bmad-output/initiative-voxharmony/initiative-voxharmony.md, section Capabilities
- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Capability map

## Notes

- Decision: 2026-12-23. No separate epic PRD: the PRD, the UX system and the architecture settle this epic, at personal stakes.
- Decision: 2026-12-23. Stories run in order, across epics too; each touches the same screens and the same core as the one before.
