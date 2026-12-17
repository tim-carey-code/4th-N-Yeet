#!/usr/bin/env python3
"""Builds the forged SFX (#925) from pinned CC0 recordings. See tools/audio/forge/README.md.

  python3 tools/audio/forge/fetch_sources.py         # once: the pinned CC0 library
  python3 tools/audio/forge/build.py                 # every cue and take -> assets/audio/sfx,
                                                     # levels -> data/audio/sfx_catalog.tres
  python3 tools/audio/forge/build.py tackle big_hit  # only these cues (catalog untouched)
  python3 tools/audio/forge/build.py --out /tmp/x    # auditions somewhere else (catalog untouched)

Take 1 of a cue is assets/audio/sfx/<cue>.wav, takes 2+ are assets/audio/sfx/takes/<cue>_<n>.wav.
Output is deterministic: same sources, same code, same bytes.
"""
import argparse
import json
import os
import sys
import zlib

import numpy as np
import pyloudnorm as pyln
import soundfile as sf

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dsp  # noqa: E402
import wire_catalog  # noqa: E402
from recipes import CUES, FREQUENT, MIX  # noqa: E402

LOCK = os.path.join(HERE, "sources.lock.json")
LEVELS = os.path.join(HERE, "levels.json")
SFX_DIR = "assets/audio/sfx"


def take_path(out, cue_id, v):
	if v == 0:
		return os.path.join(out, "%s.wav" % cue_id)
	return os.path.join(out, "takes", "%s_%d.wav" % (cue_id, v + 1))


def render(cue_id, v):
	spec = CUES[cue_id]
	r = np.random.default_rng(zlib.crc32(("forge:%s:%d" % (cue_id, v)).encode()))
	x = spec["fn"](v, r)
	return dsp.master(x, spec["peak"], spec["max_len"], spec["floor"])


def loudest_400ms(y):
	"""Loudness (LUFS) of the loudest 400 ms window: how big a short cue feels."""
	meter = pyln.Meter(dsp.SR, block_size=0.1)
	w = int(0.4 * dsp.SR)
	y = y if len(y) >= w else np.pad(y, (0, w - len(y)))
	best = -99.0
	for i in range(0, len(y) - w + 1, int(0.05 * dsp.SR)):
		best = max(best, meter.integrated_loudness(y[i: i + w]))
	return best


def volume_for(cue_id, loudness):
	vol = MIX[cue_id] - loudness
	if cue_id in FREQUENT:
		vol = min(vol, -8.0)
	return round(float(np.clip(vol, -40.0, 4.0)), 1)


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("cues", nargs="*")
	ap.add_argument("--out", default=SFX_DIR)
	a = ap.parse_args()
	names = a.cues or list(CUES)
	full = not a.cues and a.out == SFX_DIR
	levels = {}
	for cue_id in names:
		dsp.TOUCHED.clear()
		louds = []
		for v in range(CUES[cue_id]["takes"]):
			y = render(cue_id, v)
			path = take_path(a.out, cue_id, v)
			os.makedirs(os.path.dirname(path), exist_ok=True)
			sf.write(path, y.astype(np.float32), dsp.SR, subtype="PCM_16")
			louds.append(loudest_400ms(y))
			print("%-44s %.2f s  peak %5.1f dBFS  loudest400 %5.1f LUFS" % (
					path, len(y) / dsp.SR, 20 * np.log10(np.max(np.abs(y))), louds[-1]))
		mean = float(np.mean(louds))
		levels[cue_id] = dict(takes=CUES[cue_id]["takes"], loudest_400ms=round(mean, 1),
				target=MIX[cue_id], volume_db=volume_for(cue_id, mean),
				sources=sorted(dsp.TOUCHED))
	if full:
		with open(LOCK, "w") as f:
			json.dump(dict(sorted(dsp.USED.items())), f, indent=1)
			f.write("\n")
		with open(LEVELS, "w") as f:
			json.dump(levels, f, indent=1)
			f.write("\n")
		wire_catalog.wire(levels)


if __name__ == "__main__":
	main()
