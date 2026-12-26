---
title: 'Importing makes a local copy'
type: bugfix
ticket: ''
created: '2026-12-26'
status: built
baseline_revision: '32ce933af663739e4b8c087d8430758618085596'
route: 'oneshot'
route_source: 'auto'
risk: 'medium'
review: 'quick'
review_source: 'pinned'
lenses_ran: ['quick', 'adversarial', 'blind-hunter', 'edge-case-hunter', 'verification-gap', 'intent-alignment']
review_loop_iteration: 0
context:
  - _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md
  - .specify/memory/constitution.md
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Traces:** E01-REQ-02, E01-REQ-09, INV-2, INV-3

**Problem:** On the owner's phone, Import on the first screen does nothing: a file is chosen, the window closes, and there is neither a take nor a message. The app asks for access to the original file, which an app with a self-made signature can be refused, and it ignores the error.

**Approach:** Every import gets a copy that the system makes for the app. Files sent from other apps are copied through a file coordinator before they are read. Copies are removed after use, the original is left alone, and an import that fails always says why. The word "Karaoke" also fits on its button on an iPad with the largest text.

**Success signal:** A screen test chooses a real file in the file window and sees the new take. The owner imports a file from the phone and one from iCloud Drive.

</frozen-after-approval>

## Implementation Notes

- `App/Sources/App/FilePicker.swift` is the only file window. All six imports use it. The chosen file is used when the window has closed, because an alert cannot appear while it closes.
- `App/Sources/Audio/LocalCopy.swift` tells three cases apart: a copy that another app sent to `Documents/Inbox` (removed after use), another file of the app (read where it is), and a file from outside (copied, then removed). The file window owns and removes the copy that a singer chose.
- The self-signed refusal cannot be shown in a simulator. The cause is the most likely one and not proven.

- A follow-up to story 1 of the epic (`story-a-singer-keeps-takes-in-the-app`), inside the OpenSpec change `e01-studio-base`.
- `testImportingAFile` and `testPickingSoundsInTheStudio` prove the way through the file window, not the cure of the refusal.

## Review Triage Log

Pass 1, quick and adversarial lens, 29 findings with 17 causes.

- **high** -- The file was lost when the window closed before the system handed it over (both lenses). Fixed: `Handover` works in both orders, with a test.
- **medium** -- A choice could stay and be used after the next window. Fixed with the same type.
- **medium** -- Chords: the message of a failure lay under the sheet. Fixed: the sheet shows it.
- **medium** -- Copies stayed after an early return, a failed move or in `Documents/Inbox`. Fixed: the file window removes its copy, and `LocalCopy` clears the inbox file. New tests.
- **medium** -- A full device lost its advice for videos. Fixed: every failed copy names the space and the reason.
- **low** -- A MIDI file above 5 MB was refused with a wrong reason. Fixed: no limit for tracks, as before.
- **low** -- The changelog gave the likely cause as a fact, and EXPERIENCE.md had another text than the app. Fixed.
- **medium** -- The largest letters were capped on an iPad. Fixed: the picture on the button gives way to the word.
- **low** -- No test for lyrics, MIDI and the chords window. Added.
- **low** -- Ownership was read from a path. Gone with the change above.
- **medium, deferred** -- Files sent from another app while a sheet is open: the message waits under it. Older than this change.
- **low, rejected** -- `-file-to-import` leaves its file in the simulator. It is written anew each time and no other test reads it.
- **maybe-false** -- iPad window size and the sheet closing with the file window. The pictures and the new test of the Mac run settle it.
- **false** -- "Pick a song" before the analysis does nothing: the button for the chords appears only after the analysis.
- **false** -- An empty choice is silent: the system hands over at least one file.
- **false** -- No story is linked: see the notes above.
- **rejected** -- Moving the button text into a change of its own: the approved plan names it.

Pass 2, `bmad-code-review` with all four lenses, 28 findings with 20 causes.

- **medium** -- No test saw a failed import on the screen, neither from Takes nor over the chords sheet, nor afterwards in the Studio. Fixed: three screen tests choose a file without a sound first.
- **medium** -- Tracks and Karaoke never opened the file window in a test. Fixed: a sound for a track, and a karaoke song. The windows for MIDI, lyrics and guide use the same code and stay without a screen test.
- **medium** -- A sent file was removed from the inbox although its import failed. Fixed: it stays then. With a test.
- **low** -- A read error of lyrics or MIDI blamed the space. Fixed.
- **low** -- No tests for the advice of a full device, for lyrics that are too large, and for the clearing at the start. Added.
- **low** -- EXPERIENCE.md named only Takes for a full device. Fixed.
- **low, rejected** -- `Handover.open` could drop a file that nobody used: it is cleared at the next start, and no way to get there is known.
- **low, rejected** -- Space advice for every unknown error: the reason of the system follows it.
- **low, rejected** -- Small local files are read on the main actor.
- **low, rejected** -- An iCloud file from another app has no progress or cancel. The button says "Importing", and the app stays usable.
- **low, rejected** -- "Karaoke" on the iPad is judged by a picture and not by an assertion.
- **maybe-false** -- The system ends the window without a file and without a reason. The owner's phone settles it.
- **false** -- The flag of the chords sheet can stay on: it is set and cleared with the sheet, and the Studio test shows a message afterwards.
- **false** -- "Pick a song" and "Add a song" do nothing while busy: one appears after the analysis, the other is disabled.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: six lines with "ok"

**Manual checks:**
- The Mac run: app tests, `testImportingAFile` on iPhone and iPad, and its pictures
