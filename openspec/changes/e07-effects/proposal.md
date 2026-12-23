## Why

BMAD epic E07, Effects (`_bmad-output/initiative-voxharmony/tickets/epic-effects/epic-effects.md`). A singer tunes the lead to the key, from a gentle touch to the hard-tuned sound, and gives the lead and the harmonies vocal effects.

## What Changes

- Tune: strength, speed and hard tune on the shifter
- Harmonies that follow the tuned lead
- Filters, compressor, delay, reverb and the other effects
- Presets for the lead and the harmonies, with amount and size
- Effects screen

## Capabilities

- `tune`: E07-REQ-01, E07-REQ-02, E07-REQ-03, E07-REQ-04, E07-REQ-05, E07-REQ-06, E07-REQ-12
- `effects`: E07-REQ-07, E07-REQ-08, E07-REQ-09, E07-REQ-10, E07-REQ-11

## Constitution check

- I: Tune and effects are the singer's choice, and the recording stays as it was sung.
- IV: every effect is measured, and none may clip.
- VI: effects sit in the mixer that preview and export share.

## Impact

- A take sung 40 cents flat sounds in tune at full strength, measured by librosa and by the core tests.
- Every preset renders without clipping (INV-8), and the export equals the preview (INV-5).
- With everything off, the lead is the recording, sample for sample (INV-10).
- The harmonies stay in tune with the tuned lead.
