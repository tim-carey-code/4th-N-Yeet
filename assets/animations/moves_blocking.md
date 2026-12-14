# Blocking clips (animation pass, PR 717)

Hand-keyed on `base_player.glb`'s skeleton with the move pipeline (see `moves_batch2.md`). Poses are numbers in `tools/blender/moves/clips_blocking.py`. Built and exported in Tim's live Blender 5.3.1 through the Blender MCP. No library clip and no AI tool was used, so there is nothing to log in `art/prompts/`.

Before this the lockup (#231, #393) had no clips: a blocker and the defender he held ran their normal locomotion under a code lean (`PlayerVisual.lockup_pose`), which read as two men standing upright against each other.

- `block_engage_blocker` (20 frames, looping): the blocker in the lockup. Wide, bent-knee base, leaning in with a flat back, both hands inside and low on the defender's chest with the elbows tucked under them. He punches twice a loop (frames 5 and 15), sits back between punches and chops his feet in place, and his shoulders give a little to each side.
- `block_engage_defender` (20 frames, looping): the defender being held up. Lower than the blocker, short hard drive steps, hands outside and high on the blocker's shoulder pads with the elbows flared, shoulders ripping from side to side as he fights for an edge.
- The arms have lanes (`BLOCKER_HAND_X`, `DEFENDER_HAND_X` in `clips_blocking.py`): the blocker's inside and low, the defender's outside and high. Checked with the two clips face to face at 0.7, 0.75 and 0.8 m and every pairing of their frames, since the game does not sync the two loops: the arm bones stay 9 cm or more apart at 0.7 m and 15 cm at 0.8 m. Before this the forearms crossed.

## In the game

`PlayerVisual` plays them through the `move` transition while `Blocking` holds the pair (`_lockup_clip`). While a clip plays the code lean stays out, since the clip carries the lean and the punch. A shed move (Swim, Rip, Power), the knockdown fall and the get-up take over exactly as before, and a model without the clips keeps the code lean.

Both clips are in place with no root motion: each foot lifts and lands on the same spot, so nothing slides. Neither holds a ball, so they are not mirrored for handedness.

## Not done yet

- A pass-set stance for a blocker who has not met a defender yet, and a run-block drive that walks the pair downfield.
- Matching hand contact exactly: the hands reach the other man's chest and shoulders at the game's usual lockup spacing (within about 5 to 25 cm through the loop), but they are not pinned to the other body.

## Pancakes (animation pass)

- New rule in `Blocking`: when a block runs its full hold time the blocker can win it outright. The defender is thrown back `pancake_shove_m`, is on the ground for `pancake_down_s`, cannot tackle or be blocked while down, then gets up. The chance comes from the ratings (`pancake_base_chance` 0.15 at even ratings, `pancake_chance_per_point`, capped at `pancake_max_chance`) plus `pancake_yeet_bonus` while the offense's Yeet Meter is active. All in `data/rules/blocking_tuning.tres`; a base chance of 0 turns it off. These numbers are a first guess and no AI sim has been run on them.
- The defense already had the other side: a Power shed puts the blocker on the ground (#393).
- Clips: the downed man, blocker or defender, plays the existing `knockdown_fall` and `get_up`. New `block_pancake_finish` (16 frames) is the blocker's finish: he sinks and loads, punches both arms out at frame 6 as the right foot steps through, then keeps driving forward and down after the defender and ends bent over him with his hands low and his hips still down (head 1.32 m at the start, 1.00 m at frame 12). He does not stand up out of it.
- Baked and exported in Tim's live Blender through the Blender MCP (scene `AnimPass_717`) from `clips_blocking.py`. Hand-keyed; no library clip and no AI tool.
- `block_ended` reports a pancake as `shed == false`; the `defender_pancaked` signal that follows in the same tick is how a listener tells it from the pair walking apart.
