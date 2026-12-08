# Arena props

Game-ready arena props, one `.glb` each (Git LFS). Raw AI downloads stay out of the repo; each prop's prompt log is in `art/prompts/arenas/`.

| Prop | Tris | Size | Used in | Made with |
| --- | --- | --- | --- | --- |
| `jumbotron.glb` | 5,800 | 14 m wide, 13.6 m tall, base on Y = 0, front on +Z | `scenes/match/arena_dressing.gd` (`Jumbotron_*/Model`) | Gemini image, Meshy image-to-3D (paid), then `tools/art/bake_prop.py` |

Remake the jumbotron from the raw download, run from the repo root (needs `pip install -r tools/art/requirements-bake-prop.txt`, and `libopengl0` on Linux; the pinned versions are the ones that made this model):

```
python3 tools/art/bake_prop.py /abs/path/scoreboard.glb assets/arenas/jumbotron.glb
godot --headless --path . --import
```

The re-import writes `jumbotron_0.png` (the baked base colour) next to the `.glb`. If the model changes, re-measure the screen face and update `BOARD_SCREEN_CENTER` and `BOARD_SCREEN_SIZE` in `arena_dressing.gd`; the lit screen quad sits 2 cm in front of it.
