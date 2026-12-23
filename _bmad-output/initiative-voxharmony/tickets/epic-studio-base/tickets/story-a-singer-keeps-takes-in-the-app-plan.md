---
title: 'A singer keeps takes in the app'
type: feature
ticket: 1
created: '2026-12-23'
status: in-progress
baseline_revision: '8dabeefd461cb9856072ddf9aa4ad04f113f0bfa'
route: 'oneshot'
route_source: 'pinned'
risk: 'medium'
review: 'quick'
review_source: 'pinned'
lenses_ran: ['quick']
review_loop_iteration: 0
context:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
  - _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md
  - .specify/memory/constitution.md
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Traces:** E01-REQ-01, E01-REQ-02, E01-REQ-03, E01-REQ-04, E01-REQ-05, E01-REQ-06, E01-REQ-07, E01-REQ-08, E01-REQ-09, E01-REQ-10, E01-REQ-11, E01-REQ-12, E01-REQ-13, E01-REQ-14, E01-REQ-15, INV-2, INV-3, INV-9

**Problem:** This repository has a plan but no app. Version 0.3.0 lives elsewhere, keeps one recording at a time in view, and its older recordings pile up unseen in the app folder.

**Approach:** Build the first installable app from this repository: a tested core package with the shared audio types, a take library that also lists what 0.3.0 left, a recorder, an importer, a player, two branded screens, and a pipeline that tests everything and publishes a checked, unsigned IPA.

</frozen-after-approval>

## Implementation Notes

- Route: this session builds the story itself. It holds the research on the old app and the reusable core, which a fresh builder would have to repeat. Review stays with a fresh subagent.
- The take store is in `VoxCore`, not in the app, so keeping, renaming, recovering and deleting takes is tested on Linux.
- Recordings are WAV, 48 kHz, 24 bit, without the system's voice processing. Lossless input matters because four voices are made from it. A recording that was cut off is repaired and listed again (INV-3).
- A Bluetooth headset may play but not record: its microphone cuts everything above telephone quality.
- Takes are limited to 10 minutes. Four voices of that length still fit in memory. The recorder stops there and keeps the take; a longer file is refused with a reason.
- The player follows a "wish" on the audio thread without blocking (`PlaybackHead` in the core, `Deck` in the app).
- The Mac jobs run on Intel runners, because arm64 jobs waited unstarted. XcodeGen is a fixed release, because Homebrew compiles it on Intel.
- Simulator tests run in the Release configuration, because the core is far slower without optimisation.

## Plan Change Log

- 2026-12-23: E01-REQ-14 (longest take) and E01-REQ-15 (too long) added to the traces. The build had set the 10-minute limit; the review showed that no requirement named it.

## Review Triage Log

Pass 1, quick lens, 31 findings: 2 high, 9 medium, 19 low, 1 false. All real ones are fixed.

- **high** — A finished recording could be deleted when its header could not be read (INV-3). Real: `finish` treated "unreadable" as "empty". Now a file with sound in it always stays, and its header is repaired. New test: a recorder that breaks off.
- **medium** — A recorder that stops by itself went unnoticed. Real. The session now watches `isRecording`; the same test covers it.
- **medium** — The "stopped by a call" message could be lost under the closing recorder. Real. The message now waits until the recorder has closed. New UI test looks for the alert.
- **medium** — On iPad, a playing take could be sung into the new one. Real: the Studio stays open beside the list. Recording now pauses every player. New test.
- **medium** — "Microphone refused" appeared in the recorder, not on Takes. Real. It is now an alert on Takes, and Import stays in reach.
- **high** — On an iPad held upright the first screen was hidden (E01-REQ-11). Real. Takes and Studio now stand side by side in every orientation.
- **low** — Every import error blamed the file. Real, simple fix: a copy that fails names the space on the device.
- **low** — A file opened during an import was dropped. Real, simple fix: imports run side by side. New test.
- **medium** — Recordings of 0.3.0 skipped the 10-minute limit. Real. Sound is read in blocks, held once, and cut at the limit with a note in the Studio.
- **low** — Deleting a 0.3.0 recording leaves its old exports. Real. Their names do not tell the source, so the question now says that they stay.
- **medium** — A damaged or newer take document was overwritten (AD-5). Real. A copy is kept first. New tests.
- **low** — Sharing needed a long press. Real. The Studio has a share button.
- **low** — Seek cut the sample index instead of rounding (AD-2). Real, one word.
- **medium** — Play could fail in silence. Real. The Studio now says so, and the player is rebuilt after a reset of the audio service.
- **low** — The level meter differs from DESIGN.md. Real. The moving history tells a singer more than one bar, so DESIGN.md follows the app.
- **low** — Backgrounds, transport bar and spacing differ from DESIGN.md. Real, simple fixes.
- **low** — `VoxDemo` is linked by the app (AD-11). Real. I first thought that the linker drops it from device builds. The new IPA check showed that it does not, so the voice is now compiled only for tests and the simulator.
- **low** — Names for earlier and recovered takes sit in the core. Real against the written convention. The convention now allows it: the store has to name what it finds.
- **low** — Core code without callers or tests. Real. Unused helpers are gone; the transform is tested against its definition.
- **low** — XcodeGen, Pillow and others missing from the notices. Real, listed now.
- **low** — The audio check missed formats (INV-9). Real, 16 more endings and 12 more signatures.
- **low** — `check.sh` needed a newer bash than macOS has. Real, rewritten for bash 3.2.
- **medium** — Publishing could leave no build or an older one. Real. The release stays in place, one run at a time may change it, and only the newest push publishes.
- **low** — The recording test did not check sound and length. Real, it now compares every sample.
- **low** — The import test had no video with pictures. Real, it now builds an MP4 with a picture track.
- **low** — One earlier file was not checked for being left in place. Real, added.
- **medium** — No test for "rename, restart, find again". Real, added to the UI test.
- **low** — The real-microphone check had no home. Real: `docs/listening-checklist.md`.
- **false** — The reviewed state does not build its test target. Fixed in commit 760a17c before the review ended.
- **low** — The OpenSpec change named a wrong script and an absent guide. Real. The name is corrected and `docs/guide.md` exists.
- **low** — The stack table was out of date. Real, corrected.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: core tests, repository checks, ticket trace and spec validation all pass
- CI run on the pushed branch -- expected: core job and app job green, IPA artifact present

**Manual checks (if no CLI):**
- Screenshots from CI against DESIGN.md and EXPERIENCE.md
