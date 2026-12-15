#!/usr/bin/env python3
"""Renders a spectrogram contact sheet of the SFX set as one PNG.

No matplotlib/PIL needed: STFT magnitude grids are drawn with numpy and written
as a minimal PNG (zlib + crc32). Used to eyeball the #250 sound designs (trill
pattern, plate partials, crowd formants) and as the PR demo image.

    python3 tools/audio/render_sfx_sheet.py [wav_dir] [out_png]

The grid order is the catalog order: whistle, snap, throw, catch, tackle_light,
tackle, big_hit, big_hit_monster, hit_thud, wall_hit, score_sting, crowd_bed,
crowd_cheer, crowd_gasp, crowd_boo, fumble, incomplete, lateral, block_hit,
move_beat, juke, spin, dive, hurdle, wall_jump, fence_bounce, stumble,
tackle_whiff, footstep_turf, land_turf, wall_touch, ui_focus, ui_confirm,
ui_cancel, audible_chime, play_clock_tick, yeet_cash_in, turbo.
"""
import struct
import sys
import wave
import zlib
from pathlib import Path

import numpy as np

ORDER = ["whistle", "snap", "throw", "catch", "tackle_light", "tackle",
         "big_hit", "big_hit_monster", "hit_thud", "wall_hit", "score_sting",
         "crowd_bed", "crowd_cheer", "crowd_gasp", "crowd_boo", "fumble",
         "incomplete", "lateral", "block_hit", "move_beat", "juke", "spin",
         "dive", "hurdle", "wall_jump", "fence_bounce", "stumble",
         "tackle_whiff", "footstep_turf", "land_turf", "wall_touch",
         "ui_focus", "ui_confirm", "ui_cancel", "audible_chime",
         "play_clock_tick", "yeet_cash_in", "turbo"]

CELL_W, CELL_H, COLS = 320, 120, 6


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
    return x.astype(np.float64) / 32768.0


def spectrogram(x: np.ndarray, frames: int = CELL_W, nfft: int = 512) -> np.ndarray:
    hop = max(1, (len(x) - nfft) // max(frames - 1, 1))
    win = np.hanning(nfft)
    cols = []
    for i in range(frames):
        start = min(i * hop, max(len(x) - nfft, 0))
        seg = x[start:start + nfft]
        if len(seg) < nfft:
            seg = np.pad(seg, (0, nfft - len(seg)))
        m = np.abs(np.fft.rfft(seg * win))[:nfft // 2]
        cols.append(m)
    spec = np.array(cols).T  # [freq, time]
    db = 20.0 * np.log10(spec + 1e-6)
    db = np.clip(db, -75.0, -5.0)
    return (db + 75.0) / 70.0


# 3x5 digit bitmaps so each cell can be labelled without a font.
DIGITS = {
    "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "111", "001", "111"],
    "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
    "6": ["111", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "111"],
}


def write_png(path: Path, rgb: np.ndarray) -> None:
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[i].tobytes() for i in range(h))

    def chunk(kind: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    path.write_bytes(png)


def main() -> int:
    wav_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("assets/audio/sfx")
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("demos/issue-250-sfx-spectrograms.png")
    rows = (len(ORDER) + COLS - 1) // COLS
    H, W = rows * CELL_H, COLS * CELL_W
    img = np.zeros((H, W, 3), dtype=np.uint8)

    for idx, name in enumerate(ORDER):
        p = wav_dir / f"{name}.wav"
        if not p.exists():
            continue
        spec = spectrogram(read_wav(p))
        cell_r, cell_c = divmod(idx, COLS)
        y0, x0 = cell_r * CELL_H, cell_c * CELL_W
        # Heat color: dark blue -> teal -> yellow -> white.
        v = np.clip(spec, 0.0, 1.0)
        r = np.clip(2.2 * v - 0.35, 0, 1)
        g = np.clip(1.6 * v - 0.1, 0, 1)
        b = np.clip(0.4 + 1.2 * v - 1.3 * np.clip(v - 0.5, 0, 1), 0, 1)
        block = np.stack([r, g, b], axis=-1)
        # Resize nfft//2 rows down to CELL_H by max-pooling bands (log-ish).
        band = len(block) // CELL_H
        block = block[:band * CELL_H].reshape(CELL_H, band, CELL_W, 3).max(axis=1)
        img[y0:y0 + CELL_H, x0:x0 + CELL_W] = (block * 255).astype(np.uint8)
        for k, ch in enumerate(str(idx)):  # index label, top-left of the cell
            bm = DIGITS[ch]
            yy, xx = y0 + 4, x0 + 4 + k * 4
            for ry, rowbits in enumerate(bm):
                for rx, bit in enumerate(rowbits):
                    if bit == "1":
                        img[yy + ry, xx + rx] = [255, 255, 255]
    write_png(out, img)
    print(f"wrote {out} ({W}x{H}, {len(ORDER)} cells)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
