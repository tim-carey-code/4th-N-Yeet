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

## Reference skills
Optional reading from the [awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) pack (Apache-2.0). The pack is installed (see `AGENTS.md` "Game-dev skill pack"); load a skill when it helps. `AGENTS.md`, the GDD, decision records and our own skills win wherever they disagree. The pack has no sports genre, so football rules always come from our docs.
- [godot-gdscript](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot/godot-gdscript): typed GDScript style and idioms
- [godot-3d-essentials](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot/godot-3d-essentials): 3D bodies, cameras, lights
- [godot-physics](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot/godot-physics): physics bodies, layers, queries
- [physics-tuning](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/disciplines/physics-tuning): tuning speed, mass, friction by feel
- [game-feel](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/disciplines/game-feel): juice, hit-stop, responsiveness
- [camera-systems](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/disciplines/camera-systems): follow, framing, shake
- [input-systems](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/disciplines/input-systems): buffering, rebinding, controller glyphs
- [godot-animation](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot/godot-animation): AnimationPlayer and AnimationTree
