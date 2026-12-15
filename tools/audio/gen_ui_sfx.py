#!/usr/bin/env python3
"""Build the deterministic 16-bit mono UI cues for issue #248.

Issue #794 (Molten Steel UI look) swapped the focus, confirm and cancel
blips for metal sounds: a clank on focus, a slam with a hiss on confirm and a
low clunk on cancel (art bible section 6). They are still placeholders made
from sine partials and seeded noise; #250 replaces them with real audio.
"""

import math
from pathlib import Path
import random
import struct
import wave

SAMPLE_RATE = 22050
# Inharmonic partials of a struck steel plate, as ratios of the base pitch,
# with each partial's level and decay rate (1/s).
STEEL_PARTIALS = ((1.0, 1.0, 38.0), (2.76, 0.55, 52.0), (5.40, 0.32, 70.0), (8.93, 0.18, 95.0))
METAL_CUES = {
    # Duration (s), base pitch (Hz), thud pitch (Hz, 0 = none), hiss level,
    # hiss decay (1/s), linear peak, noise seed.
    "ui_focus": (0.09, 1180, 0, 0.18, 120.0, 0.24, 794),
    "ui_confirm": (0.34, 420, 70, 0.45, 9.0, 0.34, 795),
    "ui_cancel": (0.2, 260, 55, 0.12, 30.0, 0.28, 796),
}
CUES = {
    # Duration, starting and ending frequencies (Hz), and linear peak.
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


def write_metal_cue(path, duration, base_hz, thud_hz, hiss, hiss_decay, peak, seed):
    frames = int(duration * SAMPLE_RATE)
    rng = random.Random(seed)
    low = 0.0
    samples = []
    for frame in range(frames):
        t = frame / SAMPLE_RATE
        attack = min(1.0, frame / (0.0015 * SAMPLE_RATE))
        release = min(1.0, (frames - 1 - frame) / (0.015 * SAMPLE_RATE))
        ring = sum(level * math.sin(math.tau * base_hz * ratio * t) * math.exp(-decay * t)
                   for ratio, level, decay in STEEL_PARTIALS)
        thud = math.sin(math.tau * thud_hz * t) * math.exp(-28.0 * t) * 1.4 if thud_hz else 0.0
        # High-passed noise: the strike click, then the hiss of hot metal.
        noise = rng.uniform(-1.0, 1.0)
        low += 0.25 * (noise - low)
        hiss_env = math.exp(-hiss_decay * t) * min(1.0, t / 0.02 + 0.3)
        click = (noise - low) * math.exp(-400.0 * t)
        samples.append((ring + thud + click + hiss * (noise - low) * hiss_env) * attack * release)

    scale = 32767 * peak / max(map(abs, samples))
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, SAMPLE_RATE, 0, "NONE", "not compressed"))
        wav.writeframes(struct.pack(f"<{frames}h", *(round(sample * scale) for sample in samples)))


if __name__ == "__main__":
    output = Path(__file__).resolve().parents[2] / "assets" / "audio" / "sfx"
    for name, spec in METAL_CUES.items():
        write_metal_cue(output / f"{name}.wav", *spec)
    for name, spec in CUES.items():
        write_cue(output / f"{name}.wav", *spec)
