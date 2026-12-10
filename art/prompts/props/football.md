# Football (game ball, issues #214, #410)

- **Date:** 2026-12-10 (rebuilt from original 2026-12-08 Meshy placeholder)
- **Tool:** Procedural Godot 4.7.2 mesh + PBR texture generator (`tools/godot/build_football.gd`) with an original 2D "4TH & YEET" shield crest generated via Nano Banana (`image-generator`).
- **Used in:** `assets/props/football.glb` (+ `football__albedo.png`, `football__normal.png`, `football__orm.png`), instanced as the `Mesh` node of `scenes/match/ball.tscn` (the game ball in every match).
- **Licence note:** 100% original procedural 3D geometry/leather PBR maps and original fictional "4TH & YEET" crest — zero real-world NFL, Wilson, or third-party trademarks.
- **Status:** in the game (PR for #410).

## Build details

Generated with:

```text
godot --headless --path . -s res://tools/godot/build_football.gd -- \
    --shield <shield_crest.jpg> --output res://assets/props/football.glb
```

## Output specs

- **Mesh:** Single `MeshInstance3D` (`Football`), **6,608 triangles** (well under `ball_mesh_test.gd`'s 10,000-triangle budget), 2 surfaces:
  - Surface 0: Prolate lemon-tipped regulation football body (`0.28 m` along Z, `~0.172 m` X/Y, centered at origin) with 4 recessed panel seams.
  - Surface 1: Raised 3D white spine lace + 8 arched cross-laces tucking cleanly into painted dark leather eyelets.
- **Textures (`1024×1024`):**
  - `football__albedo.png`: Rich pebbled reddish-brown pro cowhide leather, darkened panel seams/eyelets, and upright "4TH & YEET" shield crest stamped on both upper panels below the laces.
  - `football__normal.png`: Fine cellular pebble + recessed seam tangent-space normal map.
  - `football__orm.png`: Pebble/seam AO (R), oiled leather roughness `0.40..0.68` / satin print `0.34` (G), metallic `0.0` (B).
