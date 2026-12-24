# VoxHarmony Constitution

Rules every change must meet. A plan, spec or task list that breaks one of these is wrong and is changed before any code is written.

## Core Principles

### I. The singer's own voice (NON-NEGOTIABLE)
Every harmony voice is made from the singer's own recording. No synthetic singer, no other person's voice, no generated audio. A shifted voice keeps the singer's vowel colour, vibrato and timing. Tune and effects may change the sound when the singer turns them on. The recording itself never changes. Drums and instruments are played by the app's own synthesiser from freely licensed sounds. Choir sounds among them are named as instruments and never take the place of a harmony voice.

### II. Singing stays private (NON-NEGOTIABLE)
Recording, analysis, harmony and export run on the device. Audio leaves it only when the singer shares or exports a file. The app makes no network requests, has no accounts and collects no analytics. Deleting a take deletes every file made from it. Nothing is ever deleted without the singer asking.

### III. No audio files in the repository
The repository is public. Nobody's singing and no song is committed, in any format. Tests make their own synthetic voices in code. Numbers measured from private samples may be committed; the samples may not. The build fetches the sounds of the instruments from their public source and checks them.

### IV. Tests gate every change
`scripts/check.sh` must pass: the VoxCore tests, the repository checks and the spec validation. CI must also pass on macOS: build, simulator tests, screenshots and the IPA check. No test is skipped or made optional to get a green run. New behaviour comes with its tests in the same change. An audio claim (pitch, vowel colour, delay, level) is measured by a test, not judged by reading code.

### V. Music comes before arithmetic
A harmony is chosen once per sung note, never per audio block. The mi–re–do rule holds in every key: sol–fa–mi above in the scale, do–la–sol below in the pentatonic. Key and chords are estimates: the app shows how sure it is, offers alternatives and lets the singer decide.

### VI. One audio path
Preview and export run the same VoxCore code, so the singer exports exactly what they heard. Musical and audio logic lives in VoxCore, which uses no Apple-only code and is tested on Linux. The app target holds only screens, recording, playback, files and the Core ML call.

### VII. Works for everyone who sings
iOS 17 or later, iPhone and iPad, portrait and landscape. VoiceOver labels, Dynamic Type, tap targets of 44 points or more, and no meaning carried by colour alone.

### VIII. Licences are respected
Third-party code, models and tools are listed in `THIRD_PARTY_NOTICES.md` with their licences, and the ones inside the app are also shown in the app. No GPL or LGPL code is linked.

## Process

- **BMAD** owns the product level: PRD, UX, architecture, epics, stories and reviews (`_bmad-output/`, `docs/`).
- **OpenSpec** owns each change: one per epic in `openspec/changes/<id>/`, archived into `openspec/specs/` when the epic ships.
- **Spec Kit** owns this constitution.
- Code review is BMAD only: `bmad-review` (adversarial) first, then the full `bmad-code-review`.

## Governance

This constitution overrides other practice. An amendment needs a version bump and a note in the change that made it.

**Version**: 1.3.0 | **Ratified**: 2026-12-23 | **Last Amended**: 2026-12-24 (I: Tune and effects by the singer's choice, for epic E07; own drums and instruments, for epic E10; I and III: real instrument sounds, fetched by the build, approved by the owner)
