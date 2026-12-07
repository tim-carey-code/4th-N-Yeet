# AGENTS.md: rules for every agent and human in this repo

This is 4th N Yeet, a 3D arcade football game in Godot 4.7 (GDScript). Read `docs/gdd/` for the design and `docs/decisions/` for settled choices before changing a rule.

## Who decides
- Two co-CEOs: you and Nick. Only a CEO merges to `main`.
- Creative approvals (art, logos, animation feel, audio): either CEO.
- Technical approvals (architecture, builds, Steam): either CEO.
- Anything big (milestone scope, team names, store page, release, money, legal): both CEOs.
- Never decide these yourself. Ask in the PR or issue.

## Working rules
- One issue, one branch, one PR. Branch names: `feature/<short-name>`, `fix/<short-name>`, `asset/<short-name>`.
- Every PR needs: what changed, how it was tested, and a short demo (GIF or test output) if it touches gameplay or UI.
- Tests are required for gameplay logic. Use gdUnit4 (or GUT); headless AI-vs-AI runs for AI changes.
- Rules, balance and teams live in `data/` as `.tres` or JSON. Do not hard-code numbers in scripts.
- No hard-coded team size. Everything must work for 7v7 and the future 11v11 (see `docs/gdd/04-field-walls-and-physics.md`).
- Player-facing text goes through the translation tables, never hard-coded in scenes.
- Keep every player-facing AI-generated asset's prompt and chosen output in `art/prompts/` with date and tool (needed for the Steam AI disclosure).

## Never
- Never commit Mixamo FBX or other raw downloads. Only the retargeted, exported `.glb` goes in `assets/`.
- Never use NFL, EA or real team names, logos, playbook names or player likenesses anywhere in the repo.
- Never add a gameplay advantage to a paid item. Paid items are cosmetic only (see `docs/gdd/16-business-model-free-to-play-cosmetics-only.md`).
- Never add online multiplayer. Single-player only.
- Never bypass hooks or CI checks.

## Definition of done
- Code runs in the editor with no errors or warnings.
- Tests pass locally and in CI.
- Steam Deck check for UI or performance changes (1280x800, controller only).
- A CEO has reviewed and merged.

## Role files
Each agent's scope and sign-off rules are in `studio/agents/`.
