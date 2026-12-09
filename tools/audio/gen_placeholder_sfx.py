#!/usr/bin/env python3
"""Generates the placeholder match SFX (issue #131) into assets/audio/sfx/.

Every sound is synthesized from sine waves and noise by this script: no
recordings, samples or AI tools are involved, so there is no third-party
licence to track. The output is deterministic (fixed noise seed). Run:

    python3 tools/audio/gen_placeholder_sfx.py [output_dir]

Mono, 16-bit, 22050 Hz WAV. These are stand-ins; the Audio Designer replaces
them with real foley later by dropping a file over the same name.

Playtest feedback (issue #227) called the first set ear-piercing, so the
waveforms are softened: harsh high harmonics are rolled off, the square-wave
components are gone, attacks and releases are smoothed and every one-shot
ends in a fade_out() so no click is cut into the buffer. Peaks sit around
-12 dBFS to -8 dBFS instead of near full scale; the mix balance lives in the
cue levels in data/audio/sfx_catalog.tres and the Master limiter in
default_bus_layout.tres keeps overlap from clipping.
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


def fade_out(x, sec):
    """Linear fade over the last sec seconds, so a buffer never ends mid-wave
    (an abrupt cut is an audible click). Only for one-shots; never on a loop."""
    x = x.copy()
    tail = min(len(x), int(sec * SR))
    if tail > 0:
        x[-tail:] *= np.linspace(1.0, 0.0, tail)
    return x


def norm(x, peak):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def whistle():
    n = t(0.75)
    vib = 2850 + 60 * np.sin(2 * np.pi * 5 * n)
    ph = 2 * np.pi * np.cumsum(vib) / SR
    # A weak 2nd harmonic only: the strong one sat at 5.7 kHz, the sensitive
    # part of the ear, and made the whistle sting. Smooth trill (no square).
    tone = np.sin(ph) + 0.15 * np.sin(2 * ph)
    trill = 0.7 + 0.3 * np.sin(2 * np.pi * 38 * n)
    fade = np.minimum(n / 0.03, 1) * np.minimum((n[-1] - n) / 0.12, 1)
    return norm(tone * trill * fade + 0.04 * bandpass(noise(0.75), 2000, 3500) * fade, 0.25)


def snap():
    n = t(0.22)
    click = bandpass(noise(0.22), 900, 3500) * env(0.22, 0.004, 0.03)
    thump = np.sin(2 * np.pi * 110 * n) * env(0.22, 0.004, 0.06)
    return norm(fade_out(click * 0.7 + thump, 0.05), 0.3)


def throw():
    d = 0.4
    n = t(d)
    sw = bandpass(noise(d), 600, 3500)
    shape = np.sin(np.pi * n / d) ** 2
    return norm(fade_out(sw * shape, 0.05), 0.35)


def catch():
    n = t(0.2)
    slap = bandpass(noise(0.2), 800, 3000) * env(0.2, 0.004, 0.03)
    body = np.sin(2 * np.pi * 220 * n) * env(0.2, 0.004, 0.05)
    return norm(fade_out(slap + 0.7 * body, 0.05), 0.3)


def tackle():
    n = t(0.4)
    thud = np.sin(2 * np.pi * 85 * n * (1 - 0.3 * n)) * env(0.4, 0.005, 0.09)
    grit = bandpass(noise(0.4), 150, 1600) * env(0.4, 0.005, 0.07)
    return norm(fade_out(thud + 0.5 * grit, 0.05), 0.4)


def big_hit():
    n = t(0.7)
    boom = np.sin(2 * np.pi * 55 * n * (1 - 0.25 * n)) * env(0.7, 0.004, 0.2)
    crack = bandpass(noise(0.7), 400, 2500) * env(0.7, 0.004, 0.06)
    grit = bandpass(noise(0.7), 100, 1200) * env(0.7, 0.005, 0.15)
    return norm(fade_out(boom + 0.5 * crack + 0.5 * grit, 0.05), 0.4)


def wall_hit():
    n = t(0.6)
    clang = sum(a * np.sin(2 * np.pi * f * n) * np.exp(-n / d)
                for f, a, d in [(310, 1.0, 0.18), (487, 0.6, 0.12), (793, 0.35, 0.09),
                                (1230, 0.15, 0.06)])
    thud = np.sin(2 * np.pi * 70 * n) * env(0.6, 0.004, 0.05)
    return norm(fade_out(clang * 0.6 + thud, 0.05), 0.3)


def score_sting():
    notes = [(523.25, 0.0), (659.25, 0.15), (783.99, 0.30), (1046.5, 0.45)]
    out = np.zeros(int(1.4 * SR))
    for f, start in notes:
        n = t(1.4 - start)
        # Sine with a soft 2nd harmonic: the old square wave filled the mix
        # with odd harmonics up to Nyquist and was the harshest sound here.
        tone = np.sin(2 * np.pi * f * n) + 0.12 * np.sin(4 * np.pi * f * n)
        part = tone * env(1.4 - start, 0.01, 0.35 if start < 0.45 else 0.6)
        i = int(start * SR)
        out[i:i + len(part)] += part
    return norm(fade_out(out, 0.15), 0.25)


def crowd_bed():
    d = 6.0
    n = t(d)
    base = bandpass(noise(d), 200, 1200)
    # Swell periods divide the length, so the loop point is seamless.
    swell = 0.7 + 0.2 * np.sin(2 * np.pi * (1 / 6) * n) + 0.1 * np.sin(2 * np.pi * (3 / 6) * n + 1)
    return norm(base * swell, 0.35)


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
