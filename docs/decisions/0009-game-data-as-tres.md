# 0009: Game data is stored as Godot .tres resources

**Status:** accepted (Dec 2026). Accepted by Tim in the team chat, 2026-12-07.

**Decision:** Teams, players, plays, formations, difficulty profiles, cosmetics and other game data in `data/` are Godot `.tres` resources, not JSON. Save games stay JSON in `user://`, versioned with migrations (`docs/gdd/14-godot-technical-architecture.md`).

**Why:** GDD page 14 already chose `.tres`: they are text files that diff cleanly in Git, agents can edit them, and Godot loads and type-checks them without a custom loader. One format means one loader and one set of tests.

**Consequences:** AGENTS.md and the Game Designer role file say `.tres`, not "`.tres` or JSON". Each kind of data gets a typed `Resource` script. A play editor or import tool that reads JSON must convert to `.tres` before the file lands in `data/`.
