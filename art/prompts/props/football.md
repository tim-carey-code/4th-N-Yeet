# Football (game ball, issues #214, #410)

- **Date:** 2026-12-10 (rebuilt from original 2026-12-08 Meshy placeholder)
- **Tool:** Procedural Godot 4.7.2 mesh + PBR texture generator (`tools/godot/build_football.gd`) with an original 2D "4TH & YEET" shield crest (`art/prompts/props/fourth_and_yeet_shield.jpg`) generated via Nano Banana (`image-generator`).
- **Used in:** `assets/props/football.glb` (+ `football__albedo.png`, `football__normal.png`, `football__orm.png`), instanced as the `Mesh` node of `scenes/match/ball.tscn` (the game ball in every match).
- **Licence note:** 100% original procedural 3D geometry/leather PBR maps and original fictional "4TH & YEET" crest — zero real-world NFL, Wilson, or third-party trademarks.
- **Status:** in the game (PR for #410).

## Shield crest prompt (2026-12-10, Nano Banana `image-generator`)

Source image saved in repo at `art/prompts/props/fourth_and_yeet_shield.jpg`.

```text
A flat 2D front-facing vector-style symmetrical heraldic sports shield logo for "4TH & YEET" on a pure solid black background with generous margins, featuring a white outer border, silver inner trim, a navy top banner with an angled white football flanked by 3 white 5-pointed stars on each side, and a white lower field with centered navy "4TH &" above bold red athletic block "YEET" lettering with a subtle navy outline.
```

## Build details

Generated with (defaults `--shield` to `res://art/prompts/props/fourth_and_yeet_shield.jpg`):

```text
godot --headless --path . -s res://tools/godot/build_football.gd
```

## Output specs

- **Mesh:** Single `MeshInstance3D` (`Football`), **6,608 triangles** (well under `ball_mesh_test.gd`'s 10,000-triangle budget), 2 surfaces:
  - Surface 0: Prolate lemon-tipped regulation football body (`0.28 m` along Z, `~0.172 m` X/Y, centered at origin) with 4 recessed panel seams.
  - Surface 1: Raised 3D white spine lace + 8 arched cross-laces tucking cleanly into painted dark leather eyelets.
- **Textures (`1024×1024`):**
  - `football__albedo.png`: Rich pebbled reddish-brown pro cowhide leather, darkened panel seams/eyelets, and upright "4TH & YEET" shield crest stamped on both upper panels below the laces.
  - `football__normal.png`: Fine cellular pebble + recessed seam tangent-space normal map.
  - `football__orm.png`: Pebble/seam AO (R), oiled leather roughness `0.40..0.68` / satin print `0.34` (G), metallic `0.0` (B).

---

## History: Original Meshy placeholder (2026-12-08, issue #214)

- **Date:** 2026-12-08
- **Tool:** Meshy on Tim's paid plan (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded yet.
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: brown leather, white stripes, cream laces, no logo, text or real brand.
- **Status:** replaced on 2026-12-10 by the procedural build above (#410).

### Prompt

Meshy text-to-3D prompt, supplied by Tim on 2026-12-08:

```text
make a worn vintage looking football
```

No reference image. Seed and task id not recorded.

### Chosen output

Raw download `football.glb` (98.6 MB, 2,005,414 triangles, about 1.9 m long, 4096 px textures), kept outside the repo on Tim's machine. Processed with `tools/godot/clean_prop.gd` (defaults): 7,832 triangles, 0.28 m long on the -Z flight axis, centred, 1024 px textures, 5.3 MB. Lower triangle counts (3,916 and 1,958) were tried and dropped: the simplifier smeared lace pixels across the leather. It was the only football generation supplied.
