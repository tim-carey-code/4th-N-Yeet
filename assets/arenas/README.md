# Arena props

Game-ready arena props, one `.glb` each (Git LFS), placed by `scenes/match/arena_dressing.gd`. Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/arenas/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `crowd_spectator.glb` | 358 | 1.8 m tall, feet on origin, faces +Z | `scenes/match/arena_dressing.gd` (`Crowd` MultiMesh, about 40 street onlookers) | Gemini concept, Meshy image-to-3D (paid), then `tools/godot/bake_crowd_prop.gd` |
| `shipping_container.glb` | 2,796 | 6.0 x 2.6 x 2.4 m, long axis on X, origin at the bottom centre | `ArenaDressing` (`Containers`, one MultiMesh behind the sidelines) | Gemini image, Meshy image-to-3D (paid), then `tools/python/bake_prop.py` |
| `weathered_building.glb` | 5,792 | 16 x 11 x 15 m, origin at the bottom centre, front on +Z | `ArenaBoardwalk` (one behind each end apron) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `neon_racoon_arcade.glb` | 5,982 | 12 x 7.2 x 10.2 m, front on +Z | `ArenaBoardwalk` (one behind each end apron) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `hot_dog_stand.glb` | 3,424 | 4 x 2.44 x 3.09 m, front on +Z | `ArenaBoardwalk` (on a deck, warm bulbs added in Godot) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `neon_ticket_booth.glb` | 3,452 | 3 x 3.17 x 3.12 m, front on +Z | `ArenaBoardwalk` (on a deck, warm bulbs added in Godot) | Meshy (Tim), then `tools/python/bake_prop.py` |
| `arcade_console.glb` | 2,962 | 2.2 x 4.5 x 2.7 m, front on +Z | `ArenaBoardwalk` (on a deck) | Meshy (Tim), then `tools/python/bake_prop.py` |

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

## Street dressing (issue #841)

The stadium stands, jumbotrons and floodlight towers are gone (their `.glb` files and prompt logs were removed). The street look is code and shaders, with no AI-made art and no outside assets, so nothing new needs a licence or an AI-disclosure entry:

- `scenes/match/arena_street.gd`: asphalt, curb, cage fence, alley facades, hoops, swings, monkey bars, tires, bench, dumpster and fire barrel, all primitive meshes merged per material.
- `assets/arenas/street/chain_fence.gdshader` and `alley_brick.gdshader`: written in this repo, no third-party code or textures.
- Light masts: built in `scenes/match/arena_dressing.gd` from cylinders and boxes.
- Still in use from earlier work: `crowd_spectator.glb` (about 40 onlookers), the containers and the boardwalk buildings (sources in `art/prompts/arenas/`).
