---
type: initiative
title: "Singers hear themselves in harmony"
okrs: ["OKR-1", "OKR-2", "OKR-3", "OKR-4", "OKR-5", "OKR-6", "OKR-7"]
sources:
  - _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md
companions:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/ux-system-voxharmony.md
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
risk: high
---

# Singers hear themselves in harmony

## Description

VoxHarmony Studio 1.0 records or imports one sung melody and returns it harmonised in the singer's own voice, on an iPhone or iPad, without a server. It is rebuilt in this repository from the 0.3.0 prototype.

## Outcome

A singer turns one recording into a harmony stack that still sounds like them, with every OKR at least passable.

## OKRs

| ID | Measure | Baseline | Passable | Good | Excellent | How Measured | Owning Children |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OKR-1 | Vowel colour kept: largest move of the first two formants, −12 to +12 semitones | 15 to 54 % | 10 % | 8 % | 4 % | Core test on synthetic vowels against the same voice singing the target pitch; repeated with Praat | epic-your-voice-in-harmony |
| OKR-2 | In time: delay behind the lead with humanising off | not compensated | 2 ms | 1 ms | 0.2 ms | Core test by cross-correlation | epic-your-voice-in-harmony |
| OKR-3 | In tune: distance from the planned pitch | one step per 46 ms | 10 cents | 5 cents | 2 cents | Core test with a separate pitch reader | epic-your-voice-in-harmony, epic-effects |
| OKR-4 | Melody read right: share of voiced frames within 20 cents | whole semitones only | 95 % | 98 % | 99.5 % | Core test on synthetic singing in five ranges, on average; repeated on 40 real singers when the tracker changes | epic-listening |
| OKR-5 | Key read right: first choice on folk songs moved through 12 keys | not measured | 90 % | 95 % | 100 % | Core test on public-domain melodies | epic-listening |
| OKR-6 | Useful chords: share of beats where the songbook chord is in one of the three proposals | not measured | 60 % | 75 % | 85 % | Core test on public-domain songs | epic-chords |
| OKR-7 | Short wait: from the end of a 60-second take to the first harmony | not measured | 20 s | 10 s | 5 s | Timed simulator test, then the owner's phone | epic-listening, epic-your-voice-in-harmony |

## Capabilities

| ID | Capability / Workstream | Owning Children | OKRs Moved |
| --- | --- | --- | --- |
| CAP-1 | Takes: record, import, keep and play sung takes | epic-studio-base | – |
| CAP-2 | Listening: read pitch, tuning, notes, key and tempo | epic-listening | OKR-4, OKR-5, OKR-7 |
| CAP-3 | Harmony planning: choose harmony notes by style, key and chord | epic-your-voice-in-harmony, epic-styles | – |
| CAP-4 | Own-voice rendering: sing the planned notes with the singer's voice | epic-your-voice-in-harmony | OKR-1, OKR-2, OKR-3, OKR-7 |
| CAP-5 | Mix and export: balance the voices and share the result | epic-your-voice-in-harmony | – |
| CAP-6 | Chords: find, show and edit chords from the melody or a song | epic-chords | OKR-6 |
| CAP-7 | Jazz improvisation: add moving lines that respect key and chords | epic-styles | – |
| CAP-8 | Ready for everyone: every screen on iPhone and iPad, accessible and documented | epic-release | – |
| CAP-9 | Effects: tune the lead to the key and colour the voices | epic-effects | OKR-3 |
| CAP-10 | Score and exchange: read the arrangement as a score and take it to other programs | epic-score-and-exchange | – |
| CAP-11 | Multitrack: build a song from several tracks and record over it | epic-multitrack | – |
| CAP-12 | Beats and instruments: add drums, instruments and a backing from the chords | epic-beats-and-instruments | – |
| CAP-13 | Karaoke: sing to any song with lyrics, a pitch guide and points | epic-karaoke-and-video | – |
| CAP-14 | Video: film every part and make one video of them | epic-karaoke-and-video | – |

## Invariants

- **INV-1 — Own voice:** The app shall build every harmony voice from the singer's own take.
- **INV-2 — On the device:** The app shall make no network request.
- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.
- **INV-4 — One choice per note:** The harmony planner shall choose each harmony pitch once per sung note.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-6 — The singer decides:** The app shall let the singer replace every estimated key, tempo and chord.
- **INV-7 — Signature rule:** The harmony planner shall answer mi–re–do with sol–fa–mi above and do–la–sol below in every major key.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.
- **INV-9 — No audio in the repository:** IF an audio file is tracked in the repository, THEN the repository check shall fail.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Done when

- Every OKR reaches at least its passable band in the tests named in its row.
- Every invariant has a test or a repository check that fails when it is broken.
- Version 1.0.0 is published as an unsigned IPA with a user guide.
- The owner has a listening checklist and has been told what could not be checked without a phone.

## Boundaries

- Non-goal: cloud processing, accounts, analytics, synthetic singers, plug-ins of other makers, video editing, working together online.
- Non-goal: signing, TestFlight and the App Store.
- Touch point: `Documents/VoxHarmony/` as 0.3.0 left it — read in place; owner: epic-studio-base.

## References

- prd — _bmad-output/initiative-voxharmony/prd-voxharmony/prd-voxharmony.md, section Epic map
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md, section Invariants and decisions
- rules — .specify/memory/constitution.md

## Notes

- Decision: 2026-12-23. The owner approved the scope, the epics and their order with the implementation plan. BMAD's checkpoints are taken by the builder within that scope, and each decision is recorded in this tree.
- Decision: 2026-12-23. The split follows the PRD's epic map. E05 completes CAP-3, which E03 starts, because the sample styles need chords.
- Decision: 2026-12-23. The owner asked for auto-tune, vocal effects like those of Smule, and support for BandLab, FL Studio, Sibelius, Pro Tools and Cubase. The first reading was files that these programs open. The owner corrected it the same day: the app itself gets the features of a digital audio workstation.
- Decision: 2026-12-23. Four epics were added: epic-effects (7) after epic-your-voice-in-harmony, because it uses the same shifter and mixer; then epic-multitrack (9), epic-beats-and-instruments (10) and epic-score-and-exchange (8), which also keeps the hand-off files, before the release.
- Decision: 2026-12-23. The owner wants the chord progression from the melody alone and also from recordings that have chords. epic-chords covers both; a take with a guitar or a piano was added (E04-REQ-12).
- Decision: 2026-12-23. Bark is not used. It generates audio and cannot read notes or chords; Basic Pitch does that job.
- Open question: how far may a voice be humanised before it sounds loose (OQ-1)? The owner answers by listening after epic-your-voice-in-harmony.
- Open question: which chord proposals feel right for the owner's songs (OQ-2)? The owner answers by listening after epic-chords.
