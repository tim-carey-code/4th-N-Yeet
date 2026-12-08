# Godot technical architecture

We build on the current stable Godot 4 release (4.7.x as of December 2026), pinned for the whole project and upgraded only between milestones. Code is GDScript, all game content is data files, and the match runs as one state machine that every system listens to.

**Key technical choices**

| Area | Choice | Why |
| --- | --- | --- |
| Engine version | Godot 4.7.x, pinned | Upgrades mid-milestone break things |
| Renderer | Forward+ (Vulkan) | Best quality on PC; runs on Steam Deck with the Deck preset |
| Language | GDScript; move hot spots to C# or a GDExtension only if profiling says so | Fast iteration; AI agents write it well; feels familiar coming from Ruby |
| Physics | Jolt, kinematic players, solved pass arcs | Control and fairness (see physics section) |
| Data | Godot Resources (.tres) for teams, players, plays, formations, arenas, difficulty | Text files diff cleanly in Git, agents can edit them |
| Saves | JSON in `user://`, versioned, with migrations | Survives updates |
| Input | Godot InputMap + per-device player slots; slot 0 uses plain action names, slot 1 `p2_`, slot 2 `p3_` (`docs/decisions/0013-input-service-rules-and-couch-co-op.md`) | Rebinding now, couch co-op later |
| Steam | GodotSteam (GDExtension): achievements, cloud saves, on-screen keyboard, Steam Input | Standard for Godot on Steam |
| Tests | gdUnit4 + headless AI-vs-AI simulations | Agents can verify their own work |
| Version control | Git + Git LFS for models, textures, audio; GitHub repo, public since December 2026 (see note below) | Large binaries |
| CI | GitHub Actions: import and run tests on pull requests; export Windows and Linux builds only by hand or on a release tag (see `CLAUDE.md`, "CI cost") | Stay inside the free tier and still get a playable build on demand |

**The repo is public.** The CEOs chose to keep the GitHub repo public (December 2026), so anyone can read everything in it. That means:

- Never commit Mixamo FBX files, raw downloads or any other file whose license forbids publishing it. Only our own exported `.glb` files go in `assets/`. Check an asset's license allows public redistribution before committing it.
- Team names, the game title and other names become public the moment they are committed. Run trademark searches before a new name lands in the repo.
- AI-generated art and its prompt log in `art/prompts/` are visible to anyone.
- The code and assets are "All rights reserved" (see `LICENSE`), not open source. Whether that notice is enough is a question for the lawyer (see GDD 18).

**Project layout**

```text
/project.godot
/AGENTS.md                 conventions for every agent
/addons/                   GodotSteam, gdUnit4, play_editor (ours)
/assets/characters/        base body, heads, hair, gear (.glb)
/assets/animations/        retargeted clips
/assets/arenas/            wreckers_mill/, bandits_boardwalk/
/assets/audio/             sfx/, music/, announcer/
/assets/ui/                logos, icons, fonts
/data/teams/               wreckers.tres, bandits.tres, ...
/data/players/             one .tres per player
/data/plays/offense/       one .tres per play
/data/plays/defense/
/data/formations/
/data/difficulty/          rookie.tres ... legend.tres
/scenes/match/             Match.tscn, Field, Scoreboard, PlayCall
/scenes/menus/             MainMenu, Pause, Settings, Franchise, Draft, CreatePlayer
/scripts/match/            MatchStateMachine, Rules, Clock, Scoring
/scripts/player/           PlayerController, MoveSet, WallMoves, Tackle
/scripts/ai/               CoachAI, PlayerBrain, Difficulty
/scripts/ball/             Ball, PassSolver
/scripts/franchise/        Season, Draft, Progression, SaveGame
/tests/                    unit tests + sim tests
/docs/gdd/  /docs/decisions/  /studio/agents/
```

**Global services (autoloads):** `GameSettings` (options), `SaveService`, `InputService` (devices, glyphs, rebinding), `AudioService` (buses, announcer queue), `SteamService` (wraps GodotSteam, safe no-op without Steam), `Events` (signal bus).

**Match state machine:** PlayCall, PreSnap (audibles, shifts), Live, Whistle (spot the ball, check first-down lines, check score), then either Turnover or the next PlayCall. A touchdown also leads to the next PlayCall, which is marked as the try; there is no separate Conversion state. Quarter/Half/Game end and Overtime hang off Whistle. Rules, clock, camera, HUD, AI and audio all react to its signals instead of calling each other.

**Match flow** (4 phases, 3 outcomes). Every play loops back to the 40-second play call.

1. **Play call (40 s)**
2. **Pre-snap, audibles**
3. **Live play**
4. **Whistle**, then "What happened?" picks one of three outcomes:

| Outcome | What happens | Next |
| --- | --- | --- |
| Normal play | Spot ball, check lines | Back to Play call |
| Turnover | Ball flips at the spot | Back to Play call |
| Touchdown | The next play call is the try (a normal play marked as the try; the run or pass choice is made on the play-call screen), then restart at own 10 | Back to Play call |

The play after a try is always a normal play. Quarter, half, game and overtime ends are checked at the whistle before the next play call.

**Built for 11v11 from day one:** team size, roster size, field size, formation slots and receiver button count all come from data. No code assumes 7.

**Performance budget (Steam Deck, 1280x800, 60 fps target with the Deck preset):** 14 players at 20k to 30k triangles with LODs, crowd as instanced low-poly or billboard meshes (MultiMesh), 1 shadowed light, baked lighting for arenas where possible. Profile on the Deck every milestone, not at the end.
