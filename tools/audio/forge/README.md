# SFX forge (#925)

Builds the match's gameplay sound effects from real CC0 recordings: each cue is two to six
layered sources plus small synthesized layers (sub booms, chain-link rattles, a sneaker
squeak, an air horn, fire), then compressed, saturated and limited so it reads heavy and
arcade. Output is deterministic.

```sh
python3 -m venv .venv && .venv/bin/pip install -r tools/audio/forge/requirements.txt
.venv/bin/python tools/audio/forge/fetch_sources.py   # pinned CC0 library, hash-checked
.venv/bin/python tools/audio/forge/build.py           # all cues -> assets/audio/sfx + catalog levels
.venv/bin/python tools/audio/forge/build.py tackle --out /tmp/try   # audition one cue elsewhere
```

After a full build, re-import in Godot (`godot --headless --path . --import`) so new take
files get their `.import` files, and revert the unrelated `.import` files the import dirties.

| File | What |
| --- | --- |
| `recipes.py` | One function per cue: which recordings, offsets, filters, levels. `MIX` holds each cue's loudness target in game; `FREQUENT` the cues tests keep at -8 dB or lower. |
| `dsp.py` | Loading, filters, dynamics, envelopes and the synth layers. |
| `build.py` | Renders every take, measures the loudest 400 ms (LUFS), sets `volume_db = MIX target - loudness` and writes `levels.json` and `sources.lock.json`. |
| `wire_catalog.py` | Writes `volume_db` and the take randomizers into `data/audio/sfx_catalog.tres`; other cues are left alone. |
| `fetch_sources.py` | Sparse-checks-out the pinned source files and verifies their SHA-256. |

Takes: take 1 is `assets/audio/sfx/<cue>.wav`, more takes are `assets/audio/sfx/takes/<cue>_<n>.wav`;
the catalog plays them through an `AudioStreamRandomizer` (no immediate repeats). Source and
licence of every file: `art/prompts/audio/sfx-forge-925.md`.

To change a sound: edit its recipe, run `build.py <cue> --out /tmp/x` to audition, then a full
`build.py` to write it and its level. To change only how loud a cue sits in the mix, edit its
`MIX` target and rebuild.
