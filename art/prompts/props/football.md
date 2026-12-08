# Football (game ball, issue #214)

- **Date:** 2026-12-08
- **Tool:** Meshy on Tim's paid plan (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded yet.
- **Used in:** `assets/props/football.glb`, instanced as the `Mesh` node of `scenes/match/ball.tscn` (the game ball in every match).
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: brown leather, white stripes, cream laces, no logo, text or real brand.
- **Status:** in the game. Prompt or input image still to be added by Tim from his Meshy history.

## Prompt

Not recorded. Tim to paste the exact Meshy prompt (or the input image's path and the prompt that made it) here.

## Chosen output

Raw download `football.glb` (98.6 MB, 2,005,414 triangles, about 1.9 m long, 4096 px textures), kept outside the repo on Tim's machine. Processed with `tools/godot/clean_prop.gd` (defaults): 7,832 triangles, 0.28 m long on the -Z flight axis, centred, 1024 px textures, 5.3 MB. Lower triangle counts (3,916 and 1,958) were tried and dropped: the simplifier smeared lace pixels across the leather. It was the only football generation supplied.
