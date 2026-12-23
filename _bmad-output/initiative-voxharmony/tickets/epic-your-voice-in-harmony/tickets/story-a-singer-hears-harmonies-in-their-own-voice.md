---
id: 1
type: story
title: "A singer hears harmonies in their own voice"
parent: epic-your-voice-in-harmony
covers: ["E03-REQ-01", "E03-REQ-02", "E03-REQ-03", "E03-REQ-04", "E03-REQ-05", "E03-REQ-06", "E03-REQ-07", "E03-REQ-08", "E03-REQ-09", "E03-REQ-10", "E03-REQ-11", "E03-REQ-12"]
okrs: ["OKR-1", "OKR-2", "OKR-3", "OKR-7"]
invariants: ["INV-1", "INV-4", "INV-5", "INV-7", "INV-8"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: ["2.2"]
refined: true
hitl: false
risk: high
---

# A singer hears harmonies in their own voice

## Description

Tapping a style plays the melody with harmony voices made from the same recording, in tune, in time and with the same vowels.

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

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-4` (one choice per note), `INV-5` (heard is exported), `INV-7` (signature rule), `INV-8` (no clipping)
- Must not change: The lead: it is the untouched recording until the singer turns on Tune or an effect.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E03-REQ-01 | Tap each style | Lead plus the voices of that style | App test and screenshot |
| E03-REQ-02 | mi–re–do in 12 major keys | sol–fa–mi above, do–la–sol below | Core test |
| E03-REQ-03 | The style list | Three styles with the 0.3.0 levels and pans | Core test |
| E03-REQ-04 | Vowels a, e, i, o, u at 110 to 330 Hz, −12 to +12 semitones | First two formants within 10 % | Core test; Praat |
| E03-REQ-05 | A melody, humanising off | Delay under 2 ms | Core test by cross-correlation |
| E03-REQ-06 | The same renders | Median pitch error under 10 cents | Core test; librosa |
| E03-REQ-07 | A step between two notes | The interval moves within 60 ms, no jump above 1 semitone per 5 ms | Core test |
| E03-REQ-08 | A vowel, an s, a vowel | The s is unshifted and at most half as loud | Core test |
| E03-REQ-09, E03-REQ-10 | One take rendered twice, then with a new seed | Same samples twice, different with the new seed, inside the limits | Core test |
| E03-REQ-11 | A lead at E2 with a lower voice | The voice moves up an octave | Core test |
| E03-REQ-12 | A 60-second take, four voices | Under 10 s in a release build | Timed app test in CI |

Verify: Render the demo take with Pop + Pentatonic and measure the voices with Praat: pitch, formants and delay are inside the limits.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-your-voice-in-harmony/epic-your-voice-in-harmony.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#studio
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-3, AD-4, AD-8, AD-9)
