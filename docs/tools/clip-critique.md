# Clip critique: render, look, fix (issue #719 item 2)

Judge a move clip from a frame sheet of its key moments, not from the final demo GIF. A GIF plays too fast to catch a one-frame pop or a hand off the ball. A sheet holds every mark still, side by side, from three cameras.

## The loop

1. **Build the clip with a sheet.** Headless:
   `blender --background --python tools/blender/moves/build.py -- assets/characters/base_player.glb /tmp/clips --clips <clip> --sheet`
   This writes `/tmp/clips/sheets/<clip>.png`. In Tim's live Blender, go through the Blender MCP instead: `sheet.live("<clip>", "/tmp/<clip>_sheet.png")` (see `tools/blender/moves/sheet.py`). It bakes in its own `Sheet_<clip>` scene and leaves the other scenes alone, so you can scrub the clip there afterwards.
2. **Read the sheet.** There is one row per camera (side, three-quarter, front) and one column per frame: frame 0, every mark, the last frame, and evenly spaced fillers. Each tile is stamped with its view, frame and mark.
3. **Write the critique** against the list below, one line per problem, naming the frame and the body part, for example "f05 side: right knee caves in past the foot".
4. **Fix the keys** in the clip's builder (`clips*.py`), build again, and put the old and new sheets side by side. Keep going until the list comes back clean.
5. **Run the numbers.** The motion QA (`build.py --strict`, #722) catches foot slide, pops, joint limits and hands off the ball. The sheet is for what numbers can't judge.

## What to look for

- **Silhouette at each mark.** Can you read the action from the side view alone? Contact, deepest load and release should each be a clear shape.
- **Weight.** Hips over the planted foot on a plant, behind it on a stop, ahead of it on a push-off. Nothing floats: something has to carry the body.
- **Feet.** A planted foot is flat on the turf and doesn't change between columns. No toes through the ground, no heel hovering on a plant.
- **Hands and ball.** On a two-hand frame both hands are on the ball. The ball hand's fingers wrap it (the fist and relaxed curl from #721).
- **Arcs.** Read the wrist, the head and the hips across the columns. They should travel on a curve, not a straight line or a zig-zag (keyrig `arc` and `ease` options, #723).
- **Overlap and follow-through.** The arms and head should settle a frame or two after the hips do, not all stop on the same frame.
- **Limbs.** Knees track over the toes, elbows bend the way they bend, and no limb twists between two neighbouring columns (#723's roll-flip fix).
- **Intersections.** No forearm through the ribs, no thigh through thigh. Check the front view for this.
- **Ends.** For a loop, the first and last columns are the same pose. For a one-shot, the last column hands off cleanly to the clip that plays after it.
- **Timing against the game.** If the game's data times the clip (#725), its marks should land where the game needs them, such as the release on the release frame.

Feel calls (how much bounce, how big a juke) belong to Tim and Nick. Item 8's contact sheets put the options side by side for them to pick.
