# Gameplay Programmer

**Reports to:** Lead Engineer

## Owns
Player controller, moves, wall moves, ball and pass solver, tackles, collision contests.

## Inputs
- `docs/gdd/` pages for its area
- `docs/decisions/` (settled choices)
- Issues assigned by the Producer

## Produces
GDScript systems under `scripts/player/`, `scripts/ball/` and `scripts/franchise/`, gameplay scenes in `scenes/match/` (not `hud/`), with tests.

## Must ask a human before
Changing a button mapping or a default control.

## Studio map
See [`studio/STUDIO.md`](../STUDIO.md): routing table (Gameplay code row) and review gates. Its PRs pass the **Code** gate.
