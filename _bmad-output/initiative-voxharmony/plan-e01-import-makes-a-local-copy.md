---
title: 'Importing makes a local copy'
type: bugfix
ticket: ''
created: '2026-12-26'
status: in-progress
baseline_revision: '32ce933af663739e4b8c087d8430758618085596'
route: 'oneshot'
route_source: 'auto'
risk: 'medium'
review: 'quick'
review_source: 'pinned'
lenses_ran: []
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
- `App/Sources/Audio/LocalCopy.swift` tells three cases apart: a copy made for an import (removed after use), another file of the app (read where it is, for example one from the app's folder in Files), and a file from outside (copied, then removed).
- The self-signed refusal cannot be shown in a simulator. The cause is the most likely one and not proven.

## Verification

**Commands:**
- `scripts/check.sh` -- expected: six lines with "ok"

**Manual checks:**
- The Mac run: app tests, `testImportingAFile` on iPhone and iPad, and its pictures
