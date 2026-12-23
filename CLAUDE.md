# Project rules

- Implementation: always through BMAD (`bmad-build`). OpenSpec describes the change; BMAD builds it.
- Code review: BMAD only: `bmad-review` (adversarial) first, then the full `bmad-code-review`. Do not use the Claude `code-review` skill.
- Change process (`docs/process.md`): a BMAD story, inside the epic's OpenSpec change, checked against the Spec Kit constitution (`.specify/memory/constitution.md`), then build, the test gate, ship, and `openspec-archive-change` when the epic ships.
- Test gate: `scripts/check.sh` on Linux or macOS, then CI for everything that needs Xcode.
- Never commit audio files. Samples and recordings stay outside the repository.
- `App/` cannot be compiled on Linux. Push and read the CI run for compile errors, simulator tests and screenshots.
