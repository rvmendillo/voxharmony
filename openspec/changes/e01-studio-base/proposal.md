## Why

BMAD epic E01, Studio base (`_bmad-output/initiative-voxharmony/tickets/epic-studio-base/epic-studio-base.md`). A singer records or imports a take, plays it back and finds it again later, in the branded app. Every push produces an IPA that can be installed.

## What Changes

- VoxCore package with the shared audio types, WAV files and FFT, tested on Linux
- The take document and the take library, with the 0.3.0 recordings
- Recorder, import and player
- Takes and Studio screens with the brand
- scripts/check.sh, scripts/check_repo.py and scripts/check_ipa.py
- GitHub Actions: core tests, build, simulator tests, screenshots, IPA, pre-release

## Capabilities

- `takes`: E01-REQ-01, E01-REQ-02, E01-REQ-03, E01-REQ-04, E01-REQ-05, E01-REQ-06, E01-REQ-07, E01-REQ-08, E01-REQ-09, E01-REQ-10, E01-REQ-11, E01-REQ-14, E01-REQ-15
- `delivery`: E01-REQ-12, E01-REQ-13

## Constitution check

- II: recordings stay in the app folder; no networking code; a delete always asks first.
- III: no audio file is tracked, and a check enforces it.
- IV: core, app and pipeline checks come with the change.
- VI: the app target holds only screens, recording, playback and files.
- VIII: the notices list what the repository uses.

## Impact

- A build from this repository opens on an iPhone simulator, records, imports, lists and plays a take.
- Recordings in the 0.3.0 folder appear in the list, and are still there after the app has run (INV-3).
- CI publishes an IPA whose contents were checked, and fails when an audio file is tracked (INV-9).
- The project holds no networking code (INV-2).
