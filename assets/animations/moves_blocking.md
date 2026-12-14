# Blocking clips (animation pass, PR 717)

Hand-keyed on `base_player.glb`'s skeleton with the move pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_blocking.py`. Built and exported in Tim's live Blender 5.3.1 through the Blender MCP. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Before this the lockup (#231, #393) had no clips: a blocker and the defender he held ran their normal locomotion under a code lean (`PlayerVisual.lockup_pose`), which read as two men standing upright against each other.

- `block_engage_blocker` (20 frames, looping): the blocker in the lockup. Wide, bent-knee base, both hands up inside on the defender's chest. He punches twice a loop (frames 5 and 15), sits back between punches and chops his feet in place, and his shoulders give a little to each side.
- `block_engage_defender` (20 frames, looping): the defender being held up. Lower than the blocker, short hard drive steps, hands on the blocker's chest, shoulders ripping from side to side as he fights for an edge.

## In the game

`PlayerVisual` plays them through the `move` transition while `Blocking` holds the pair (`_lockup_clip`). While a clip plays the code lean stays out, since the clip carries the lean and the punch. A shed move (Swim, Rip, Power), the knockdown fall and the get-up take over exactly as before, and a model without the clips keeps the code lean.

Both clips are in place with no root motion: each foot lifts and lands on the same spot, so nothing slides. Neither holds a ball, so they are not mirrored for handedness.

## Not done yet

- A pass-set stance for a blocker who has not met a defender yet, and a run-block drive that walks the pair downfield.
- Matching hand contact exactly: the clips reach to chest height at the game's usual lockup spacing, but the hands are not pinned to the other body.

## Pancakes (animation pass)

- New rule in `Blocking`: when a block runs its full hold time the blocker can win it outright. The defender is thrown back `pancake_shove_m`, is on the ground for `pancake_down_s`, cannot tackle or be blocked while down, then gets up. The chance comes from the ratings (`pancake_base_chance` 0.15 at even ratings, `pancake_chance_per_point`, capped at `pancake_max_chance`) plus `pancake_yeet_bonus` while the offense's Yeet Meter is active. All in `data/rules/blocking_tuning.tres`; a base chance of 0 turns it off. These numbers are a first guess and no AI sim has been run on them.
- The defense already had the other side: a Power shed puts the blocker on the ground (#393).
- Clips: the downed man, blocker or defender, plays the existing `knockdown_fall` and `get_up`. New `block_pancake_finish` (16 frames) is the blocker's finish: he sinks, drives up through the defender with both arms locking out at frame 6 as the right foot steps through, stands over him and settles.
- Exported with the headless Blender from `clips_blocking.py` while the live session was down, then baked and exported again in Tim's live Blender through the Blender MCP (scene `AnimPass_717`): the keyframe data is identical, so the committed file was kept. Hand-keyed; no library clip and no AI tool.
