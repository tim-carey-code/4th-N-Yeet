# Arenas

Game-ready arena dressing models, one `.glb` each (Git LFS). Raw AI downloads stay out of the repo. Each model's prompt log is in `art/prompts/arenas/`.

| Model | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `floodlight_tower.glb` | 4,950 | 20 m tall, base centre at origin, lamps face -Z, 1024 px albedo + metal/roughness | `scenes/match/arena_dressing.gd` (`Tower_*/Model`, 4 per arena) | Gemini concept, Meshy image-to-3D (paid), then `tools/art/rebake_prop.py` and `tools/godot/clean_prop.gd` |

Remake the tower from the raw download. Run these from the repo root (setup for the Python step is at the top of `tools/art/rebake_prop.py`):

```
/tmp/venv/bin/python -I tools/art/rebake_prop.py /abs/path/floodlight_tower_raw.glb /tmp/tower_baked.glb --tris 4950
godot --headless --path . -s res://tools/godot/clean_prop.gd -- \
  --input /tmp/tower_baked.glb --output "$PWD/assets/arenas/floodlight_tower.glb" \
  --target-tris 4950 --length 20 --orient upright --yaw-deg 180 --name FloodlightTower
godot --headless --path . --import
```

The re-import writes the `floodlight_tower__*.png` textures next to the `.glb`. If the lamp bank moves in a new model, update `ArenaDressing.LAMP_BANK_Y_M` so the spotlights sit on it.
