# Arena props

Game-ready arena dressing meshes, one `.glb` each (Git LFS). Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/arenas/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `crowd_spectator.glb` | 358 | 1.8 m tall, feet on origin, faces +Z | `scenes/match/arena_dressing.gd` (`Crowd` MultiMesh) | Gemini concept, Meshy image-to-3D (paid), then `tools/godot/bake_crowd_prop.gd` |

The spectator has no texture. Each triangle carries one baked colour in vertex RGB and a hoodie mask in vertex alpha; `crowd_spectator.gdshader` paints masked triangles with each instance's custom data colour (`CROWD_COLORS`).

Remake it from the two Meshy downloads of the same generation, run from the repo root:

```
godot --headless --path . -s res://tools/godot/bake_crowd_prop.gd -- \
  --input /abs/path/fan_low_poly.glb --color-from /abs/path/fan.glb \
  --output "$PWD/assets/arenas/crowd_spectator.glb"
godot --headless --path . --import
```

The `.import` file turns off LODs and shadow meshes: the MultiMesh draws one LOD and the crowd casts no shadows.
