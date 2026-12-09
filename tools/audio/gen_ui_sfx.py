#!/usr/bin/env python3
"""Build the deterministic 16-bit mono UI cues for issue #248."""

import math
from pathlib import Path
import struct
import wave

SAMPLE_RATE = 22050
CUES = {
    # Duration, starting and ending frequencies (Hz), and linear peak.
    "ui_focus": (0.055, 800, 650, 0.22),
    "ui_confirm": (0.14, 540, 920, 0.32),
    "ui_cancel": (0.13, 620, 310, 0.27),
    "audible_chime": (0.22, 730, 1140, 0.34),
    "play_clock_tick": (0.065, 490, 320, 0.25),
    "yeet_cash_in": (0.42, 160, 970, 0.36),
}


def write_cue(path, duration, start_hz, end_hz, peak):
    frames = int(duration * SAMPLE_RATE)
    phase = 0.0
    samples = []
    for frame in range(frames):
        progress = frame / (frames - 1)
        frequency = start_hz + (end_hz - start_hz) * progress
        phase += math.tau * frequency / SAMPLE_RATE
        attack = min(1.0, frame / (0.004 * SAMPLE_RATE))
        release = min(1.0, (frames - 1 - frame) / (0.02 * SAMPLE_RATE))
        tone = math.sin(phase) + 0.1 * math.sin(2 * phase)
        samples.append(tone * attack * release * math.exp(-4 * progress))

    scale = 32767 * peak / max(map(abs, samples))
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, SAMPLE_RATE, 0, "NONE", "not compressed"))
        wav.writeframes(struct.pack(f"<{frames}h", *(round(sample * scale) for sample in samples)))


if __name__ == "__main__":
    output = Path(__file__).resolve().parents[2] / "assets" / "audio" / "sfx"
    for name, spec in CUES.items():
        write_cue(output / f"{name}.wav", *spec)
