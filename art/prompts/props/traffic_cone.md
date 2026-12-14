# Traffic cone (knockable street prop, issue #557)

- **Date:** 2026-12-13
- **Tool:** Claude, writing Blender 5.3.1 Python (first built live through the Blender MCP).
- **Used in:** `assets/props/traffic_cone.glb`, the `Mesh` node of `scenes/props/traffic_cone.tscn`. Replaces the placeholder cylinder.
- **Licence note:** original procedural geometry and flat colours. No textures, text, logos or brands.
- **Status:** waiting for a CEO's OK on the look.

## Prompt

From Tim, 2026-12-13: "idk whats a good asset we can test the MCP for 4th n yeet?" and then "yeah swap that into the game". No reference image, no seed.

## Chosen output

The first build: 362 triangles, 0.7 m tall, two off-white bands, clipped-corner rubber base. Rebuild it with `tools/blender/make_cone.py`.
