---
id: 1
type: story
title: "A singer keeps takes in the app"
parent: epic-studio-base
covers: ["E01-REQ-01", "E01-REQ-02", "E01-REQ-03", "E01-REQ-04", "E01-REQ-05", "E01-REQ-06", "E01-REQ-07", "E01-REQ-08", "E01-REQ-09", "E01-REQ-10", "E01-REQ-11", "E01-REQ-12", "E01-REQ-13", "E01-REQ-14", "E01-REQ-15"]
okrs: []
invariants: ["INV-2", "INV-3", "INV-9"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: []
refined: true
hitl: false
risk: medium
---

# A singer keeps takes in the app

## Description

A singer records or imports a take, plays, renames and deletes it, and sees the recordings of 0.3.0. The build comes out of this repository as an installable IPA.

## Requirements

- **E01-REQ-01 — Record:** WHEN the singer taps Record, the app shall record the microphone into a new take.
- **E01-REQ-02 — Import:** WHEN the singer picks an audio or video file, the app shall copy its sound into a new take.
- **E01-REQ-03 — Play:** WHEN the singer taps Play, the app shall play the open take from the playhead.
- **E01-REQ-04 — List:** The app shall list every take with its name, date and length, newest first.
- **E01-REQ-05 — Rename:** WHEN the singer renames a take, the app shall keep the new name after a restart.
- **E01-REQ-06 — Delete:** WHEN the singer confirms a delete, the app shall remove the take with every file made from it.
- **E01-REQ-07 — Old recordings:** WHEN the app opens, the app shall list the recordings that version 0.3.0 left on the device.
- **E01-REQ-08 — Microphone refused:** IF microphone access is refused, THEN the app shall offer a button that opens Settings.
- **E01-REQ-09 — Unreadable file:** IF a picked file holds no readable sound, THEN the app shall say so without adding a take.
- **E01-REQ-10 — Interrupted recording:** IF a call or another app interrupts a recording, THEN the app shall keep the recorded sound as a take.
- **E01-REQ-11 — Brand:** The first screen shall show the VoxHarmony Studio mark, its name and the signature "by Rey".
- **E01-REQ-12 — IPA:** WHEN a push passes every check, the pipeline shall publish an unsigned IPA.
- **E01-REQ-13 — IPA check:** IF the IPA lacks an expected part, THEN the pipeline shall fail.
- **E01-REQ-14 — Longest take:** WHEN a recording reaches 10 minutes, the app shall stop the recording and keep the take.
- **E01-REQ-15 — Too long:** IF a picked file is longer than 10 minutes, THEN the app shall say so without adding a take.

## Invariants & Boundaries

- Binding invariants: `INV-2` (on the device), `INV-3` (nothing lost), `INV-9` (no audio in the repository)
- Must not change: The files in `Documents/VoxHarmony/` that 0.3.0 wrote.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E01-REQ-01 | A recorder that delivers a known tone | A take with that tone and its length | App test with a fake input; the real microphone is on the listening checklist |
| E01-REQ-02 | WAV, M4A and MP4 files with a known tone | A take with the same length and pitch | App test |
| E01-REQ-03 | A take, playhead at 1 s | Playback starts at 1 s and stops at the end | App test on the player |
| E01-REQ-04, E01-REQ-05 | Three takes, one renamed, library opened again | Newest first, new name kept | App test |
| E01-REQ-06 | Delete one of two takes | Its folder is gone, the other is untouched | App test |
| E01-REQ-07 | A folder with `Vocal-*.m4a`, `Imported-*` and `VoxHarmony-*.m4a` | The first two are listed, the third is not, no file moved | App test |
| E01-REQ-08 | Permission refused | Message with Open Settings; Import works | UI test with a launch argument |
| E01-REQ-09 | A text file named `.m4a` | The message from EXPERIENCE.md; no new take | App test |
| E01-REQ-10 | A call; a recorder that the system ends by force | A take with the sound so far, and a message | App tests and UI test |
| E01-REQ-14, E01-REQ-15 | A limit of 2 s and a longer recording; a limit of 1 s and a longer file | The take is kept; the file is refused with a reason | App test |
| E01-REQ-11 | First launch | Mark, name and signature are on the screen | Screenshot in CI |
| E01-REQ-12, E01-REQ-13 | A normal build; a copy with one part removed | IPA published; the check fails and names the part | CI run; `scripts/check_ipa.py` run on a damaged copy |

Verify: In the simulator, import a file, play it, rename it, restart the app and find it under the new name. Download the IPA from the CI run and list its contents.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-studio-base/epic-studio-base.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#information-architecture
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#state-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-1, AD-2, AD-5, AD-10, AD-11)
