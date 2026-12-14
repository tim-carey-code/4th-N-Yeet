# Feel picks from contact sheets (issue #719 item 8)

A contact sheet shows one clip at five strengths of motion, so Tim and Nick can pick the feel by looking, not by describing it. Feel calls belong to the CEOs (AGENTS.md "Who decides").

## Reading a sheet

Each row is an option, and each column is a key frame of the clip: frame 0, every mark, and the last frame. Every tile is stamped with its option, frame and mark.

| Option | Strength | Meaning |
|---|---|---|
| A | x0.6 | much calmer |
| B | x0.8 | a bit calmer |
| C | x1.0 | the clip as built today |
| D | x1.2 | a bit bigger |
| E | x1.4 | much bigger |

The strength scales how far every pose key moves away from the straight line between the clip's first and last key: crouch depth, lean, arm swing, step width. The first and last poses stay exactly as built, so every option still blends from and into the same run or stance, and a spin still turns all the way round. A foot never goes lower than the clip's lowest foot. Timing doesn't change. Where the game's data sets a clip's length (#725), the length stays tied to that data.

The first tile of each row says `QA: ok`, or names what the motion QA (#722) finds wrong with that option beyond the clip's known issues, for example `pop` or `knee limit`. Such an option still works as a direction, but it needs a key fixed before it ships.

## Recording a pick

Put the number in `tools/blender/moves/feel_picks.json`, for example `"juke_left": 1.2`, then rebuild the clip. `build.py` applies it on every build, so the pick survives later changes to the keys. A pick for one side of a left/right pair also covers the other side (`juke_left` covers `juke_right`), unless that side has its own entry. A value between the options (1.1) works too. Leaving a clip out means C.

## Making a sheet

```
blender --background --python tools/blender/moves/picks.py -- \
    assets/characters/base_player.glb /tmp/picks --clips juke_left --view front
```

Use `--view` front for side-to-side moves, side for runs, jumps and throws, and q34 for spins.

## The first sheets

These are in `demos/issue-719-picks/`:

| Clip | View | QA by option |
|---|---|---|
| `juke_left` | front | E: pop |
| `plant_cut_left` | front | D: pop; E: pop, knee limit |
| `spin_move` | q34 | all ok |
| `hurdle` | side | D, E: knee limit |
| `run_stop` | side | all ok |
| `tackle_big_hit_defender` | side | all ok |
| `qb_throw_bullet` | side | A: elbow limit |
