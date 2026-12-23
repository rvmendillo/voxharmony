---
id: 2
type: story
title: "A singer balances the voices and shares the result"
parent: epic-your-voice-in-harmony
covers: ["E03-REQ-13", "E03-REQ-14", "E03-REQ-15", "E03-REQ-16", "E03-REQ-17", "E03-REQ-18"]
okrs: []
invariants: ["INV-1", "INV-4", "INV-5", "INV-7", "INV-8"]
context: ["_bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md", "_bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md", "_bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md", ".specify/memory/constitution.md"]
after: [1]
refined: true
hitl: false
risk: medium
---

# A singer balances the voices and shares the result

## Description

Each voice has a level, a pan, mute and solo that work while playing. The result leaves the app as M4A, WAV or stems.

## Requirements

- **E03-REQ-13 — Voice strip:** WHILE the take plays, the app shall apply level, pan, mute and solo changes within 100 ms.
- **E03-REQ-14 — Heard is exported:** WHEN the singer exports a mix, the app shall write the samples that the preview plays.
- **E03-REQ-15 — Formats:** The app shall export a mix as M4A or as WAV.
- **E03-REQ-16 — Stems:** WHEN the singer exports stems, the app shall write one WAV file for the lead and for each voice.
- **E03-REQ-17 — Level:** The mixer shall keep every output sample at or below −1 dBFS.
- **E03-REQ-18 — No space:** IF an export cannot be written, THEN the app shall remove the partial file before naming the cause.

## Invariants & Boundaries

- Binding invariants: `INV-1` (own voice), `INV-4` (one choice per note), `INV-5` (heard is exported), `INV-7` (signature rule), `INV-8` (no clipping)
- Must not change: The planned notes and the stems made by the first story.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| E03-REQ-13 | Move a level while blocks are pulled | The change is in the next block, without a click | Core test |
| E03-REQ-14 | Preview blocks of any size against one export | Equal samples | Core test |
| E03-REQ-15 | Export M4A and WAV | Both open again with the right length and pitch | App test |
| E03-REQ-16 | A style with two voices | Three WAV files that add up to the mix before the limiter | Core test and app test |
| E03-REQ-17 | Every voice at full level | Peak at or below −1 dBFS | Core test |
| E03-REQ-18 | A folder that cannot be written | No partial file, the message from EXPERIENCE.md | App test |

Verify: Export the demo take as WAV and compare it with the preview render: every sample is equal.

## References

- parent — _bmad-output/initiative-voxharmony/tickets/epic-your-voice-in-harmony/epic-your-voice-in-harmony.md, section Requirements
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#component-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/EXPERIENCE.md#state-patterns
- design — _bmad-output/initiative-voxharmony/ux-system-voxharmony/DESIGN.md
- architecture — _bmad-output/initiative-voxharmony/arch-spine-voxharmony/arch-spine-voxharmony.md (AD-5, AD-6)
