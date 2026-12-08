# Arena props

Game-ready arena props, one `.glb` each (Git LFS), placed by `scenes/match/arena_dressing.gd`. Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/arenas/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `shipping_container.glb` | 2,796 | 6.0 x 2.6 x 2.4 m, long axis on X, origin at the bottom centre | `ArenaDressing` (`Containers`, one MultiMesh behind the side stands) | Meshy image-to-3D (paid), then `tools/python/bake_prop.py` |

Remake the container from the raw download, run from the repo root (setup steps are at the top of the script):

```
/tmp/bakevenv/bin/python tools/python/bake_prop.py --input /abs/path/shipping_container_raw.glb \
  --output "$PWD/assets/arenas/shipping_container.glb" --target-tris 2800 --size 6,2.6,2.4
godot --headless --path . --import
```

The re-import writes the `shipping_container_*.png` textures (0 base colour, 1 ORM, 2 normal) next to the `.glb`.
