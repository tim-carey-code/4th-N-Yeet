#!/usr/bin/env python3
"""Import Tim's chosen sound pack (issue #250) into assets/audio/sfx/.

Usage: python3 tools/audio/import_sound_pack.py PACK_DIR

The pack (Tim's local 4NY-game-sounds folder) is not in the repo. This script
only converts: stereo to mono (average of both channels); scales a file down if
it peaks above the repo limit (0.5 = -6 dBFS, or 0.3 for the frequent gameplay
cues, see tests/audio/sfx_test.gd); and, for those gameplay cues, trims a clip of
a second or more to 0.97 s with a 30 ms fade-out (the test wants them under 1 s).
No resampling, no other processing. Files whose name is a cue in
data/audio/sfx_catalog.tres replace that cue's file; the rest go to
assets/audio/sfx/unwired/ (staged, no catalog cue or code yet).
"""
import array
import hashlib
import json
import re
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "assets/audio/sfx"
PEAK_LIMIT = 0.5
# Cues that fire often: quieter and under a second (tests/audio/sfx_test.gd, #247).
GAMEPLAY = {"fumble", "incomplete", "lateral", "block_hit", "move_beat", "juke", "spin",
            "dive", "hurdle", "wall_jump", "fence_bounce"}
GAMEPLAY_PEAK = 0.3
GAMEPLAY_MAX_S = 0.97
FADE_S = 0.03
# Kept from main on purpose: the Molten Steel metal UI cues (#794 / #806).
KEEP_MAIN = {"ui_focus.wav", "ui_confirm.wav", "ui_cancel.wav"}
# Dropped by Tim.
DROPPED = {"crowd_stomp_clap.wav"}


def convert(src: Path, dst: Path) -> dict:
    with wave.open(str(src)) as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        assert width == 2, f"{src.name}: not 16-bit"
        raw = array.array("h")
        raw.frombytes(w.readframes(n))
    if ch == 2:
        mono = array.array("h", [(raw[i] + raw[i + 1]) // 2 for i in range(0, len(raw), 2)])
    else:
        assert ch == 1, f"{src.name}: {ch} channels"
        mono = raw
    gameplay = src.stem in GAMEPLAY
    trimmed = False
    if gameplay and len(mono) >= rate * 1.0 - 1:
        mono = mono[: int(rate * GAMEPLAY_MAX_S)]
        fade = int(rate * FADE_S)
        for i in range(fade):
            j = len(mono) - fade + i
            mono[j] = int(mono[j] * (1.0 - (i + 1) / fade))
        trimmed = True
    peak = max((abs(s) for s in mono), default=0) / 32768.0
    limit = GAMEPLAY_PEAK if gameplay else PEAK_LIMIT
    scale = 1.0
    if peak > limit:
        scale = limit / peak
        mono = array.array("h", [int(round(s * scale)) for s in mono])
    dst.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(dst), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(mono.tobytes())
    return {"channels_in": ch, "rate": rate, "seconds": round(len(mono) / rate, 3),
            "peak_in": round(peak, 3), "scaled": round(scale, 3), "trimmed": trimmed,
            "sha256": hashlib.sha256(dst.read_bytes()).hexdigest()}


def main() -> None:
    pack = Path(sys.argv[1])
    catalog = set(re.findall(r"sfx/([a-z_0-9]+\.wav)", (ROOT / "data/audio/sfx_catalog.tres").read_text()))
    report = {}
    for src in sorted(pack.glob("*.wav")):
        name = src.name
        if name in DROPPED or name in KEEP_MAIN:
            continue
        dst = SFX / name if name in catalog else SFX / "unwired" / name
        report[name] = {"to": str(dst.relative_to(ROOT)), **convert(src, dst)}
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
