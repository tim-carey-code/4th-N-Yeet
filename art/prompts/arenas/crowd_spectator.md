# Crowd spectator (cheering fan, issue #219)

- **Date:** 2026-12-08
- **Tools:** Gemini (concept image), then Meshy image-to-3D on Tim's paid plan (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded.
- **Used in:** `assets/arenas/crowd_spectator.glb`, drawn hundreds of times from the `Crowd` MultiMesh in `scenes/match/arena_dressing.gd` (every arena).
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: plain hoodie, jeans and sneakers, no logo, text or real brand.
- **Status:** in the game.

## Prompt

There was no Meshy text prompt. Tim made a concept image in Gemini from the prompt written in issue #219, then ran Meshy image-to-3D on that image.

Gemini concept image prompt (from issue #219):

```text
Stylized low-poly 3D game character prop of a street-football fan spectator standing and cheering with both arms raised in a V shape, wearing a plain light-grey hoodie, dark jeans, and sneakers, simple chunky heroic proportions matching arcade sports games, smooth clean shapes with no fine clutter, neutral light-grey jacket so it can be tinted in-engine, isolated centered full-body view on a plain solid white background, straight front three-quarter angle, even soft studio lighting, no text, no logos, no ground shadow.
```

The Gemini concept image itself is not in the repo.

## Chosen output

Two raw downloads from the same Meshy generation, kept outside the repo on Tim's machine:

- Textured high-poly mesh: 28.8 MB, 796,728 triangles, 1.9 m tall, 2048 px albedo, metal/rough and normal textures.
- Meshy "low poly" export: 3.9 MB, 2,866 triangles, same frame, normal map only (no colour).

Processed with `tools/godot/bake_crowd_prop.gd` (defaults): the low-poly mesh simplified to 358 triangles, one flat colour per triangle sampled from the high-poly albedo, hoodie tint mask in vertex alpha, 1.8 m tall, feet on the origin, facing +Z, no textures, 64 KB. The next simplifier step up (716 triangles) looked a little smoother up close but is over the 600-triangle budget; at stand distance the two read the same. It was the only fan generation supplied.
