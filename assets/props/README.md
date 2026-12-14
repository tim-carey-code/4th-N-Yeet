# Props

Game-ready props, one `.glb` each (Git LFS). Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/props/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `football.glb` | 7,832 | 0.28 m long, long axis on -Z, centred | `scenes/match/ball.tscn` (`Mesh`) | Meshy (paid), then `tools/godot/clean_prop.gd` |
| `traffic_cone.glb` | 362 | 0.7 m tall, 0.38 m base, origin at the bottom | `scenes/props/traffic_cone.tscn` (`Mesh`) | Blender script, `tools/blender/make_cone.py` |

Remake the football from the raw download, run from the repo root:

```
godot --headless --path . -s res://tools/godot/clean_prop.gd -- \
  --input /abs/path/football_raw.glb --output "$PWD/assets/props/football.glb"
godot --headless --path . --import
```

The re-import writes the `football__*.png` textures next to the `.glb`. Check a close-up after changing `--target-tris`: below about 7.8k triangles, lace pixels smear onto the leather.

`clean_prop.gd` also has `--orient upright` for props that stand on the ground, and `--name` for the node name. For Meshy models with too many UV seams to simplify (the floodlight tower), run `tools/art/rebake_prop.py` first. See `assets/arenas/README.md`.
