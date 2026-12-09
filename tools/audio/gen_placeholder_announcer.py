#!/usr/bin/env python3
"""Generates the placeholder announcer callouts (issues #167, #180) into
assets/audio/announcer/.

Every callout is a short stadium-organ-style riff synthesized from sine waves
by this script: no recordings, samples or AI tools are involved, so there is
no third-party licence to track and nothing for the Steam AI disclosure. The
output is deterministic (fixed noise seed). Run:

    python3 tools/audio/gen_placeholder_announcer.py [output_dir]

Mono, 16-bit, 22050 Hz WAV, each under 2 s. These are stand-ins so playtests
have something to hear; the Audio Designer replaces them with real announcer
audio later by dropping a file over the same name.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 22050
rng = np.random.default_rng(167)

# Drawbar-ish organ timbre: harmonic -> amplitude.
TIMBRE = [(1, 1.0), (2, 0.55), (3, 0.3), (4, 0.16)]
VIBRATO_HZ = 5.5
VIBRATO_CENTS = 12


def t(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def bandpass(x, lo, hi):
    """Circular FFT band-pass."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, len(x))


def env(sec, attack, decay):
    n = t(sec)
    e = np.minimum(n / max(attack, 1e-4), 1.0) * np.exp(-n / decay)
    return e


def norm(x, peak=0.7):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def note(freq, sec, attack=0.01, decay=0.35):
    """One organ note with a soft start transient."""
    n = t(sec)
    vib = 2 ** (VIBRATO_CENTS / 1200 * np.sin(2 * np.pi * VIBRATO_HZ * n))
    ph = 2 * np.pi * freq * n * vib
    tone = np.zeros_like(n)
    for harmonic, amp in TIMBRE:
        tone += amp * np.sin((harmonic) * ph)
    puff = 0.12 * bandpass(noise(sec), 500, 3000) * env(sec, 0.002, 0.03)
    return (tone * env(sec, attack, decay) + puff) * np.minimum((n[-1] - n) / 0.05, 1)


def riff(notes, gap=0.16, note_len=0.5, decay=0.35):
    """Notes as (freq, start) with a tail of note_len past the last start."""
    total = notes[-1][1] + note_len
    out = np.zeros(int(total * SR))
    for freq, start in notes:
        part = note(freq, note_len, decay=decay)
        i = int(start * SR)
        out[i:i + len(part)] += part
    return out


def midi(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def touchdown():
    return riff([(midi(72), 0.0), (midi(76), 0.16), (midi(79), 0.32), (midi(84), 0.48)],
                note_len=0.85, decay=0.45)


def first_down():
    return riff([(midi(67), 0.0), (midi(72), 0.15)], note_len=0.45)


def fourth_down():
    return riff([(midi(72), 0.0), (midi(67), 0.18), (midi(63), 0.36)],
                note_len=0.6, decay=0.3)


def interception():
    return riff([(midi(76), 0.0), (midi(72), 0.18), (midi(69), 0.36)],
                note_len=0.65, decay=0.4)


def forced_fumble():
    # A dissonant stab: the tritone says "loose ball!".
    n = t(0.9)
    stab = np.zeros(int(0.9 * SR))
    for f in (midi(60), midi(66), midi(72)):
        stab += np.sin(2 * np.pi * f * n) * env(0.9, 0.004, 0.16)
    return norm(stab + 0.2 * bandpass(noise(0.9), 800, 4000) * env(0.9, 0.002, 0.05))


def big_hit():
    n = t(1.3)
    boom = np.sin(2 * np.pi * 60 * n * (1 - 0.3 * n)) * env(1.3, 0.002, 0.18)
    rise = riff([(midi(55), 0.25), (midi(62), 0.45)], note_len=0.6, decay=0.3)
    out = np.zeros(int(1.3 * SR))
    out[:len(boom)] += boom
    out[:len(rise)] += rise[:len(out)]
    return norm(out)


def wall_catch():
    return riff([(midi(88), 0.0), (midi(88), 0.14), (midi(93), 0.28)],
                note_len=0.55, decay=0.3)


def sack():
    # Issue #180: a low thud, then a falling "down he goes" slide.
    n = t(1.2)
    thud = np.sin(2 * np.pi * 70 * n * (1 - 0.35 * n)) * env(1.2, 0.002, 0.14)
    fall = riff([(midi(74), 0.18), (midi(70), 0.34), (midi(65), 0.5)],
                note_len=0.6, decay=0.28)
    out = np.zeros(int(1.2 * SR))
    out[:len(thud)] += thud
    out[:len(fall)] += fall[:len(out)]
    return norm(out)


LINES = {
    "touchdown": touchdown,
    "first_down": first_down,
    "fourth_down": fourth_down,
    "interception": interception,
    "forced_fumble": forced_fumble,
    "big_hit": big_hit,
    "wall_catch": wall_catch,
    # Added last so the shared noise seed leaves the older lines unchanged.
    "sack": sack,
}


def write(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/audio/announcer")
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in LINES.items():
        write(out / f"{name}.wav", fn())
        print("wrote", out / f"{name}.wav")


if __name__ == "__main__":
    main()
