# Shipping container (perimeter prop, issue #220)

- **Date:** 2026-12-08
- **Tool:** concept image made in Gemini; Meshy image-to-3D on Tim's paid plan (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded.
- **Used in:** `assets/arenas/shipping_container.glb`, placed by `scenes/match/arena_dressing.gd` (`Containers`) in rows behind both side stands, some stacked two high. Visual only.
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: plain corrugated steel, rust on the edges, closed ribbed doors, no text, numbers, logo or real brand.
- **Status:** in the game.

## Prompt

There was no Meshy text prompt (Tim, 2026-12-08). The concept image was made in Gemini from the prompt written in issue #220, then fed to Meshy image-to-3D:

```text
Stylized semi-realistic 3D game prop of a weathered industrial corrugated steel shipping container, desaturated slate-grey and dark gunmetal painted metal with subtle rust along the edges, heavy corner castings and ribbed steel doors closed on one end, chunky readable game-art proportions, painted stylized PBR look, isolated centered full-object view on a plain solid light-grey background, three-quarter front angle, even soft studio lighting, no graffiti text, no letters, no numbers, no logos, no ground shadow.
```

The Gemini concept image is not in the repo. Seed: not recorded.

## Chosen output

Raw download `shipping_container.glb` (66.3 MB, 1,928,604 triangles, three 4096 px textures), kept outside the repo on Tim's machine. Tim also supplied Meshy's own low-poly export (`shipping_container_low_poly.glb`, 6,112 triangles); it was not used because it carries only a normal map, no colour texture.

Processed with `tools/python/bake_prop.py` (`--target-tris 2800 --size 6,2.6,2.4 --texture-size 1024`): 2,796 triangles, 6.0 x 2.6 x 2.4 m, origin at the bottom centre, fresh UVs with base colour, ORM and normal baked at 1024 px. `tools/godot/clean_prop.gd` was tried first: Meshy's fragmented UV islands stop its simplifier at 7,532 triangles (over the 3,000 budget) and its close-up showed the same speckles as the football, so the container is re-baked instead.

**What worked:** for boxy props, simplify to the budget with the UV seams welded and bake the textures onto new UVs; it stays clean at a third of the triangles.
