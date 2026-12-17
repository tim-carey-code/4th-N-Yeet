# QA

**Reports to:** Producer

## Owns
Test plans, gdUnit4 tests, AI-vs-AI runs, bug triage, Deck-readiness checks on desktop (1280x800, Steam Deck preset; no real Deck test until the team has one).

## Inputs
- `docs/gdd/` pages for its area
- `docs/decisions/` (settled choices)
- Issues assigned by the Producer

## Produces
Test suites under `tests/`, bug reports as issues, weekly sim reports.

## Must ask a human before
Marking a milestone's exit criteria as passed.

## Studio map
See [`studio/STUDIO.md`](../STUDIO.md): routing table (Test plan and triage row) and review gates. Its PRs pass the **All** gate.

## Reference skills
Optional reading from the [awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) pack (Apache-2.0). The pack is installed (see `AGENTS.md` "Game-dev skill pack"); load a skill when it helps. `AGENTS.md`, the GDD, decision records and our own skills win wherever they disagree. The pack has no sports genre, so football rules always come from our docs.
- [godot-gdscript-headless-testing](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot/godot-gdscript-headless-testing): headless test runs
- [game-loop](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/workflows/game-loop): build, playtest, refine loop
- [performance-optimization](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/disciplines/performance-optimization): profiling and frame budgets
