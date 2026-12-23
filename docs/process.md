# How changes are made: BMAD, Spec Kit and OpenSpec

Three spec-driven frameworks work together. BMAD leads. All three are installed as Claude Code skills in `.claude/skills/`.

| Layer | Framework | Lives in | Skills |
|---|---|---|---|
| Product: PRD, UX, architecture, epics, stories, reviews | **BMAD** | `_bmad-output/initiative-voxharmony/`, `docs/`, `_bmad/` | `bmad-*` (for example `bmad-build`, `bmad-code-review`) |
| Rules every change must meet | **Spec Kit** constitution | `.specify/memory/constitution.md` | `speckit-constitution` |
| Each epic as a change, and the living specs | **OpenSpec** 2.4.1 | `openspec/changes/<id>/`, `openspec/specs/` | `openspec-propose`, `openspec-apply-change`, `openspec-archive-change` |

## The flow

1. **Ticket.** A request becomes a BMAD story in an epic (`_bmad-output/initiative-voxharmony/tickets/`).
2. **Change.** `openspec-propose` writes one change per epic with a proposal, delta specs and tasks. The proposal names the epic and the constitution principles it touches.
3. **Check.** `npx @fission-ai/openspec@2.4.1 validate --all --strict` passes, and `tickets.py status` and `tickets.py trace` show no gaps.
4. **Build.** `bmad-build` plans, builds and reviews one story at a time. Tests come with the code.
5. **Gate.** `scripts/check.sh` passes here, then CI passes on macOS.
6. **Review.** At the end of an epic: `bmad-review` (adversarial), then the full `bmad-code-review`.
7. **Ship.** CHANGELOG, version, pre-release from CI.
8. **Archive.** `openspec-archive-change` merges the delta specs into `openspec/specs/`.

The tools are not dependencies of the app. To refresh them: `npx skills update -p -y` for BMAD, `uvx --from git+https://github.com/github/spec-kit.git specify init --here --force --non-interactive --integration claude --script sh --ignore-agent-tools` for Spec Kit, and `npx @fission-ai/openspec@2.4.1 init --tools claude --scope project` for OpenSpec. Read what they change before committing.

## Side by side, not colliding

| Framework | Writes to | Never writes to |
|---|---|---|
| BMAD | `_bmad/` (config), `_bmad-output/` (documents, tickets, plans, reviews), `docs/` | `specs/`, `openspec/`, `.specify/` |
| Spec Kit | `.specify/` (constitution, templates), `specs/NNN-name/` | `openspec/`, `_bmad*` |
| OpenSpec | `openspec/changes/`, `openspec/specs/` | `specs/`, `_bmad*` |

They link instead: an OpenSpec proposal names its BMAD epic, and each story lists the documents it follows.
