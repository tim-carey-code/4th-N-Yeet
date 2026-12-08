#!/usr/bin/env python3
"""Generates the placeholder match SFX (issue #131) into assets/audio/sfx/.

Every sound is synthesized from sine waves and noise by this script: no
recordings, samples or AI tools are involved, so there is no third-party
licence to track. The output is deterministic (fixed noise seed). Run:

    python3 tools/audio/gen_placeholder_sfx.py [output_dir]

Mono, 16-bit, 22050 Hz WAV. These are stand-ins; the Audio Designer replaces
them with real foley later by dropping a file over the same name.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 22050
rng = np.random.default_rng(131)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def bandpass(x, lo, hi):
    """Circular FFT band-pass; also keeps looping beds seamless."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, len(x))


def env(sec, attack, decay):
    n = t(sec)
    e = np.minimum(n / max(attack, 1e-4), 1.0) * np.exp(-n / decay)
    return e


def norm(x, peak=0.8):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def whistle():
    n = t(0.75)
    vib = 2850 + 60 * np.sin(2 * np.pi * 5 * n)
    ph = 2 * np.pi * np.cumsum(vib) / SR
    tone = np.sin(ph) + 0.4 * np.sin(2 * ph)
    trill = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 38 * n))
    fade = np.minimum(n / 0.02, 1) * np.minimum((n[-1] - n) / 0.08, 1)
    return norm(tone * trill * fade + 0.05 * bandpass(noise(0.75), 2500, 4000) * fade)


def snap():
    n = t(0.22)
    click = bandpass(noise(0.22), 1500, 6000) * env(0.22, 0.001, 0.02)
    thump = np.sin(2 * np.pi * 110 * n) * env(0.22, 0.002, 0.06)
    return norm(click * 0.8 + thump)


def throw():
    d = 0.4
    n = t(d)
    sw = bandpass(noise(d), 800, 5000)
    shape = np.sin(np.pi * n / d) ** 2
    return norm(sw * shape)


def catch():
    n = t(0.2)
    slap = bandpass(noise(0.2), 1000, 5000) * env(0.2, 0.001, 0.025)
    body = np.sin(2 * np.pi * 220 * n) * env(0.2, 0.001, 0.05)
    return norm(slap + 0.7 * body)


def tackle():
    n = t(0.4)
    thud = np.sin(2 * np.pi * 85 * n * (1 - 0.3 * n)) * env(0.4, 0.002, 0.09)
    grit = bandpass(noise(0.4), 200, 2500) * env(0.4, 0.002, 0.07)
    return norm(thud + 0.5 * grit)


def big_hit():
    n = t(0.7)
    boom = np.sin(2 * np.pi * 55 * n * (1 - 0.25 * n)) * env(0.7, 0.002, 0.2)
    crack = bandpass(noise(0.7), 600, 6000) * env(0.7, 0.001, 0.05)
    grit = bandpass(noise(0.7), 100, 1500) * env(0.7, 0.003, 0.15)
    return norm(boom + 0.7 * crack + 0.5 * grit)


def wall_hit():
    n = t(0.6)
    clang = sum(a * np.sin(2 * np.pi * f * n) * np.exp(-n / d)
                for f, a, d in [(310, 1.0, 0.18), (487, 0.7, 0.12), (793, 0.5, 0.09),
                                (1230, 0.3, 0.06)])
    thud = np.sin(2 * np.pi * 70 * n) * env(0.6, 0.001, 0.05)
    return norm(clang * 0.6 + thud)


def score_sting():
    notes = [(523.25, 0.0), (659.25, 0.15), (783.99, 0.30), (1046.5, 0.45)]
    out = np.zeros(int(1.4 * SR))
    for f, start in notes:
        n = t(1.4 - start)
        tone = np.sign(np.sin(2 * np.pi * f * n)) * 0.3 + np.sin(2 * np.pi * f * n)
        part = tone * env(1.4 - start, 0.005, 0.35 if start < 0.45 else 0.6)
        i = int(start * SR)
        out[i:i + len(part)] += part
    return norm(out)


def crowd_bed():
    d = 6.0
    n = t(d)
    base = bandpass(noise(d), 250, 1800)
    # Swell periods divide the length, so the loop point is seamless.
    swell = 0.7 + 0.2 * np.sin(2 * np.pi * (1 / 6) * n) + 0.1 * np.sin(2 * np.pi * (3 / 6) * n + 1)
    return norm(base * swell, 0.5)


CUES = {
    "whistle": whistle, "snap": snap, "throw": throw, "catch": catch,
    "tackle": tackle, "big_hit": big_hit, "wall_hit": wall_hit,
    "score_sting": score_sting, "crowd_bed": crowd_bed,
}


def write(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx")
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in CUES.items():
        write(out / f"{name}.wav", fn())
        print("wrote", out / f"{name}.wav")


if __name__ == "__main__":
    main()
