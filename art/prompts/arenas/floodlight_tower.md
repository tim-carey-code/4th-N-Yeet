# Floodlight tower (arena dressing, issue #217)

- **Date:** 2026-12-08
- **Tools:** Gemini (concept image), then Meshy image-to-3D on Tim's paid plan. Tim made both (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded.
- **Used in:** `assets/arenas/floodlight_tower.glb`, instanced four times (one per corner) by `ArenaDressing._build_towers()` in `scenes/match/arena_dressing.gd`, in every match arena.
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: dark steel truss, six cream lamp faces, a service platform, no logo, text or real brand.
- **Status:** in the game.

## Prompt

Step 1, Gemini image generation. Tim used the concept image prompt written in issue #217:

```text
Stylized semi-realistic 3D game prop of a rugged urban street-football floodlight tower, weathered dark gunmetal steel truss pole with a rectangular bank of six warm industrial stadium floodlights at the top, chunky readable silhouette, slight rust and bolted brackets, painted stylized PBR look, isolated centered full-object view on a plain solid light-grey background, three-quarter front angle, even soft studio lighting, no ground shadow, no text, no logos, no background scenery.
```

Step 2, Meshy image-to-3D. No text prompt: Tim uploaded the Gemini image and pressed Generate with the default settings. The concept image itself is not in the repo. Seed and task id not recorded.

## Chosen output

Raw download `floodlight_tower.glb` (50.6 MB, 1,260,866 triangles, about 1.92 m tall, three 2048 px textures), kept outside the repo on Tim's machine. It was the only tower generation supplied.

Processing, to meet the issue's budget (at most 5,000 triangles, 1024 px textures):

1. `tools/art/rebake_prop.py --tris 4950`: decimates the geometry with MeshLab, lays out fresh UVs and bakes the albedo and metal/roughness maps from the raw model at 1024 px. The normal map is dropped.
2. `tools/godot/clean_prop.gd --orient upright --length 20 --yaw-deg 180 --target-tris 4950`: 20 m tall (`ArenaDressing.TOWER_HEIGHT_M`), base centre at the origin, lamps facing -Z.

Result: 4,950 triangles, 8.4 m by 20 m by 4.3 m, 3.8 MB.

Tried and dropped:
- `clean_prop.gd` alone: Godot's simplifier stops at 13,720 triangles, because it won't collapse across Meshy's thousands of UV seams.
- MeshLab's texture-aware decimation to 4,950 triangles: it reaches the budget but drags dark texels across the lamp faces (jagged black wedges). Re-baking keeps the lamps round and clean.

Known loss at this budget: the small service platform on one side of the pole thins out to a few floating panels. It isn't noticeable from the match camera.
