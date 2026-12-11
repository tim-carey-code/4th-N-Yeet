# Arena props

Game-ready arena props, one `.glb` each (Git LFS), placed by `scenes/match/arena_dressing.gd`. Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/arenas/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `jumbotron.glb` | 5,800 | 14 m wide, 13.6 m tall, base on Y = 0, front on +Z | `scenes/match/arena_dressing.gd` (`Jumbotron_*/Model`) | Gemini image, Meshy image-to-3D (paid), then `tools/art/bake_prop.py` |
| `floodlight_tower.glb` | 4,950 | 20 m tall, base centre at origin, lamps face -Z, 1024 px albedo + metal/roughness | `scenes/match/arena_dressing.gd` (`Tower_*/Model`, 4 per arena) | Gemini concept, Meshy image-to-3D (paid), then `tools/art/rebake_prop.py` and `tools/godot/clean_prop.gd` |
| `crowd_spectator.glb` | 358 | 1.8 m tall, feet on origin, faces +Z | `scenes/match/arena_dressing.gd` (`Crowd` MultiMesh) | Gemini concept, Meshy image-to-3D (paid), then `tools/godot/bake_crowd_prop.gd` |
| `shipping_container.glb` | 2,796 | 6.0 x 2.6 x 2.4 m, long axis on X, origin at the bottom centre | `ArenaDressing` (`Containers`, one MultiMesh behind the side stands) | Gemini image, Meshy image-to-3D (paid), then `tools/python/bake_prop.py` |
| `weathered_building.glb` | 5,792 | 16 x 11 x 15 m, origin at the bottom centre, front on +Z | `ArenaBoardwalk` (one behind each end stand) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `neon_racoon_arcade.glb` | 5,982 | 12 x 7.2 x 10.2 m, front on +Z | `ArenaBoardwalk` (one behind each end stand) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `hot_dog_stand.glb` | 3,424 | 4 x 2.44 x 3.09 m, front on +Z | `ArenaBoardwalk` (on a deck, warm bulbs added in Godot) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `neon_ticket_booth.glb` | 3,452 | 3 x 3.17 x 3.12 m, front on +Z | `ArenaBoardwalk` (on a deck, warm bulbs added in Godot) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `arcade_console.glb` | 2,962 | 2.2 x 4.5 x 2.7 m, front on +Z | `ArenaBoardwalk` (on a deck) | Meshy (Tim), then `tools/python/bake_prop.py` |

## Jumbotron

Remake the jumbotron from the raw download, run from the repo root (needs `pip install -r tools/art/requirements-bake-prop.txt`, and `libopengl0` on Linux; the pinned versions are the ones that made this model):

```
python3 tools/art/bake_prop.py /abs/path/scoreboard.glb assets/arenas/jumbotron.glb
godot --headless --path . --import
```

The re-import writes `jumbotron_0.png` (the baked base colour) next to the `.glb`. If the model changes, re-measure the screen face and update `BOARD_SCREEN_CENTER` and `BOARD_SCREEN_SIZE` in `arena_dressing.gd`; the lit screen quad sits 2 cm in front of it.

## Floodlight tower

Remake the tower from the raw download. Run these from the repo root (setup for the Python step is at the top of `tools/art/rebake_prop.py`):

```
/tmp/venv/bin/python -I tools/art/rebake_prop.py /abs/path/floodlight_tower_raw.glb /tmp/tower_baked.glb --tris 4950
godot --headless --path . -s res://tools/godot/clean_prop.gd -- \
  --input /tmp/tower_baked.glb --output "$PWD/assets/arenas/floodlight_tower.glb" \
  --target-tris 4950 --length 20 --orient upright --yaw-deg 180 --name FloodlightTower
godot --headless --path . --import
```

The re-import writes the `floodlight_tower__*.png` textures next to the `.glb`. If the lamp bank moves in a new model, update `ArenaDressing.LAMP_BANK_Y_M` so the spotlights sit on it.

## Shipping container

`tools/art/bake_prop.py` bakes only base colour. The container's raw export also has metal/roughness and normal maps (the corrugation reads from the normal map), so it uses `tools/python/bake_prop.py`, which bakes all three. Remake it from the raw download, run from the repo root (setup steps are at the top of the script):

```
/tmp/bakevenv/bin/python tools/python/bake_prop.py --input /abs/path/shipping_container_raw.glb \
  --output "$PWD/assets/arenas/shipping_container.glb" --target-tris 2800 --size 6,2.6,2.4
godot --headless --path . --import
```

The re-import writes the `shipping_container_*.png` textures (0 base colour, 1 ORM, 2 normal) next to the `.glb`.

## Crowd spectator

The spectator has no texture. Each triangle carries one baked colour in vertex RGB and a hoodie mask in vertex alpha; `crowd_spectator.gdshader` paints masked triangles with each instance's custom data colour (`CROWD_COLORS`).

Remake it from the two Meshy downloads of the same generation, run from the repo root:

```
godot --headless --path . -s res://tools/godot/bake_crowd_prop.gd -- \
  --input /abs/path/fan_low_poly.glb --color-from /abs/path/fan.glb \
  --output "$PWD/assets/arenas/crowd_spectator.glb"
godot --headless --path . --import
```

The `.import` file turns off LODs and shadow meshes: the MultiMesh draws one LOD and the crowd casts no shadows.
