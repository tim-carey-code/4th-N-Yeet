#!/usr/bin/env python3
"""Build the deterministic crowd reaction placeholders for issue #249.

Filtered noise shaped by an envelope: a cheer swells and rings out, a gasp is a
quick rising inhale, a boo is a low falling drone. Mono 16-bit 22.05 kHz, peaks
at or under 0.5 (issue #227). No recordings or third-party samples.
"""

import math
from pathlib import Path
import random
import struct
import wave

SAMPLE_RATE = 22050

# Duration (s), attack (s), decay time constant (s), noise lowpass cutoff start
# and end (Hz), tone (Hz, 0 for none) and its mix, linear peak.
CUES = {
    "crowd_cheer": (1.6, 0.25, 0.9, 2600, 1400, 0, 0.0, 0.40),
    "crowd_gasp": (0.7, 0.30, 0.25, 900, 3200, 0, 0.0, 0.34),
    "crowd_boo": (1.4, 0.20, 0.8, 500, 320, 140, 0.45, 0.38),
}


def write_cue(path, seed, spec):
    duration, attack, decay, cut_start, cut_end, tone_hz, tone_mix, peak = spec
    rng = random.Random(seed)
    frames = int(duration * SAMPLE_RATE)
    low = 0.0
    samples = []
    for frame in range(frames):
        t = frame / SAMPLE_RATE
        progress = frame / (frames - 1)
        cutoff = cut_start + (cut_end - cut_start) * progress
        alpha = 1.0 - math.exp(-math.tau * cutoff / SAMPLE_RATE)
        low += alpha * (rng.uniform(-1.0, 1.0) - low)
        envelope = min(1.0, t / attack) * math.exp(-max(0.0, t - attack) / decay)
        envelope *= min(1.0, (frames - 1 - frame) / (0.03 * SAMPLE_RATE))
        wobble = 1.0 + 0.25 * math.sin(math.tau * 6.0 * t)
        value = low * (1.0 - tone_mix) + tone_mix * math.sin(math.tau * tone_hz * t) * (tone_hz > 0)
        samples.append(value * envelope * wobble)

    scale = 32767 * peak / max(map(abs, samples))
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, SAMPLE_RATE, 0, "NONE", "not compressed"))
        wav.writeframes(struct.pack(f"<{frames}h", *(round(sample * scale) for sample in samples)))


if __name__ == "__main__":
    output = Path(__file__).resolve().parents[2] / "assets" / "audio" / "sfx"
    for index, (name, spec) in enumerate(CUES.items()):
        write_cue(output / f"{name}.wav", 249 + index, spec)
