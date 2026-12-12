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


def shifted(x, start):
    """x delayed by start seconds inside a buffer of the same length."""
    out = np.zeros(len(x))
    i = min(int(start * SR), len(x))
    out[i:] = x[:len(x) - i]
    return out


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


# --- On-field gameplay cues (issue #247) -----------------------------------
# Soft and short on purpose: these fire often, so they are quieter than the
# hits above (peaks -18 dBFS to -10 dBFS). They are added to the end of CUES
# so the noise generator is drawn in the same order for the first nine cues
# and those files stay byte-identical.


def fumble():
    n = t(0.4)
    thump = np.sin(2 * np.pi * 120 * n) * env(0.4, 0.004, 0.06)
    rattle = bandpass(noise(0.4), 250, 1500) * env(0.4, 0.004, 0.05)
    # Two small bounces as the ball skips loose.
    skip = np.sin(2 * np.pi * 150 * n) * env(0.4, 0.003, 0.04)
    bounce = 0.6 * shifted(skip, 0.12) + 0.35 * shifted(skip, 0.24)
    return norm(fade_out(thump + 0.5 * rattle + bounce, 0.06), 0.25)


def incomplete():
    n = t(0.3)
    fall = np.sin(2 * np.pi * (190 - 80 * n) * n) * env(0.3, 0.006, 0.07)
    turf = bandpass(noise(0.3), 200, 1200) * env(0.3, 0.006, 0.05)
    return norm(fade_out(fall + 0.5 * turf, 0.05), 0.2)


def lateral():
    d = 0.25
    n = t(d)
    whip = bandpass(noise(d), 800, 2500) * np.sin(np.pi * n / d) ** 2
    tone = np.sin(2 * np.pi * 330 * n) * env(d, 0.01, 0.08)
    return norm(fade_out(whip + 0.15 * tone, 0.05), 0.18)


def block_hit():
    n = t(0.15)
    pop = bandpass(noise(0.15), 300, 1200) * env(0.15, 0.003, 0.025)
    body = np.sin(2 * np.pi * 140 * n) * env(0.15, 0.003, 0.03)
    return norm(fade_out(pop + 0.7 * body, 0.04), 0.15)


def move_beat():
    d = 0.3
    n = t(d)
    swish = bandpass(noise(d), 1000, 3500) * np.sin(np.pi * n / d) ** 2
    tone = np.sin(2 * np.pi * (300 + 220 * n / d) * n) * np.sin(np.pi * n / d) ** 2
    return norm(fade_out(swish + 0.2 * tone, 0.05), 0.2)


def juke():
    n = t(0.2)
    # Two quick foot plants, one each way.
    plant = bandpass(noise(0.2), 1500, 4000) * env(0.2, 0.003, 0.02)
    out = plant + 0.8 * shifted(plant, 0.09)
    return norm(fade_out(out, 0.05), 0.15)


def spin():
    d = 0.35
    n = t(d)
    swirl = bandpass(noise(d), 500, 2500) * (0.65 + 0.35 * np.sin(2 * np.pi * 9 * n)) \
        * np.sin(np.pi * n / d) ** 2
    return norm(fade_out(swirl, 0.06), 0.18)


def dive():
    d = 0.5
    n = t(d)
    whoosh = bandpass(noise(d), 400, 2200) * np.sin(np.pi * np.minimum(n / 0.35, 1.0) / 2) ** 2 \
        * np.exp(-np.maximum(n - 0.35, 0) / 0.04)
    land = shifted(np.sin(2 * np.pi * 90 * n) * env(d, 0.004, 0.06), 0.35)
    return norm(fade_out(whoosh * 0.6 + land, 0.06), 0.25)


def hurdle():
    d = 0.3
    n = t(d)
    up = bandpass(noise(d), 700, 2800) * np.exp(-n / 0.07) * np.minimum(n / 0.01, 1.0)
    tick = shifted(bandpass(noise(d), 300, 1200) * env(d, 0.003, 0.02), 0.2)
    return norm(fade_out(up + 0.6 * tick, 0.05), 0.18)


def wall_jump():
    d = 0.3
    n = t(d)
    plant = bandpass(noise(d), 200, 900) * env(d, 0.003, 0.03)
    thump = np.sin(2 * np.pi * 100 * n) * env(d, 0.004, 0.05)
    chirp = np.sin(2 * np.pi * (260 + 160 * n / d) * n) * env(d, 0.02, 0.08)
    return norm(fade_out(plant + thump + 0.3 * chirp, 0.05), 0.22)


def fence_bounce():
    d = 0.5
    n = t(d)
    # Chain link: inharmonic partials under 1.2 kHz, rattled by a fast tremolo.
    rattle = sum(a * np.sin(2 * np.pi * f * n) * np.exp(-n / dec)
                 for f, a, dec in [(520, 1.0, 0.16), (740, 0.6, 0.12), (1090, 0.3, 0.09)])
    tremolo = 0.6 + 0.4 * np.sin(2 * np.pi * 25 * n)
    thud = np.sin(2 * np.pi * 80 * n) * env(d, 0.004, 0.04)
    return norm(fade_out(rattle * tremolo * 0.5 + thud, 0.06), 0.2)


# --- Tackle tiers, stumble and whiff (issue #471). Appended after the older
# cues so the shared noise generator keeps every earlier file byte-identical.

def tackle_light():
    """A tap wrap: shorter and higher than `tackle`, mostly a soft pad slap."""
    n = t(0.25)
    thud = np.sin(2 * np.pi * 120 * n * (1 - 0.25 * n)) * env(0.25, 0.004, 0.05)
    slap = bandpass(noise(0.25), 300, 2200) * env(0.25, 0.004, 0.04)
    return norm(fade_out(thud + 0.6 * slap, 0.04), 0.3)


def big_hit_monster():
    """The biggest hit: `big_hit` with a deeper boom, a sharper crack and a
    longer rumble tail (about 15 percent lower in pitch)."""
    n = t(0.95)
    boom = np.sin(2 * np.pi * 46 * n * (1 - 0.2 * n)) * env(0.95, 0.004, 0.3)
    crack = bandpass(noise(0.95), 500, 3000) * env(0.95, 0.002, 0.05)
    grit = bandpass(noise(0.95), 80, 1000) * env(0.95, 0.005, 0.22)
    return norm(fade_out(boom + 0.6 * crack + 0.5 * grit, 0.08), 0.45)


def hit_thud():
    """Low thud layered under a monster hit: sub-bass only, nothing above 200 Hz."""
    n = t(0.5)
    sub = np.sin(2 * np.pi * 38 * n * (1 - 0.3 * n)) * env(0.5, 0.006, 0.14)
    body = bandpass(noise(0.5), 40, 180) * env(0.5, 0.006, 0.1)
    return norm(fade_out(sub + 0.4 * body, 0.06), 0.4)


def stumble():
    """A scuff: cleats skidding on turf, a short band-limited noise swish."""
    d = 0.28
    n = t(d)
    scuff = bandpass(noise(d), 700, 3200) * np.sin(np.pi * n / d) ** 1.5
    knock = np.sin(2 * np.pi * 150 * n) * env(d, 0.004, 0.04)
    return norm(fade_out(scuff * 0.8 + 0.3 * knock, 0.05), 0.22)


def tackle_whiff():
    """A defender grabs air: a fast low swish with no impact."""
    d = 0.3
    n = t(d)
    sw = bandpass(noise(d), 400, 2200) * np.sin(np.pi * (n / d) ** 0.7) ** 2
    return norm(fade_out(sw, 0.05), 0.2)


# --- Footsteps, landings and wall touches (issue #550). Appended after the older
# cues so the shared noise generator keeps every earlier file byte-identical.

def footstep_turf():
    """A cleat on turf: a short dull scuff and a soft low thump."""
    d = 0.12
    n = t(d)
    scuff = bandpass(noise(d), 400, 2500) * env(d, 0.004, 0.02)
    thump = np.sin(2 * np.pi * 95 * n) * env(d, 0.003, 0.025)
    return norm(fade_out(scuff + 0.8 * thump, 0.035), 0.12)


def land_turf():
    """Both feet land: a heavier thump with a turf crunch."""
    d = 0.22
    n = t(d)
    crunch = bandpass(noise(d), 300, 2000) * env(d, 0.004, 0.04)
    thump = np.sin(2 * np.pi * 70 * n) * env(d, 0.004, 0.06)
    return norm(fade_out(crunch + 1.1 * thump, 0.05), 0.2)


def wall_touch():
    """A hand or shoulder meets padding or fence: a short low slap."""
    d = 0.14
    n = t(d)
    slap = bandpass(noise(d), 250, 1400) * env(d, 0.003, 0.03)
    body = np.sin(2 * np.pi * 120 * n) * env(d, 0.003, 0.035)
    return norm(fade_out(slap + 0.8 * body, 0.04), 0.16)


CUES = {
    "whistle": whistle, "snap": snap, "throw": throw, "catch": catch,
    "tackle": tackle, "big_hit": big_hit, "wall_hit": wall_hit,
    "score_sting": score_sting, "crowd_bed": crowd_bed,
    "fumble": fumble, "incomplete": incomplete, "lateral": lateral,
    "block_hit": block_hit, "move_beat": move_beat, "juke": juke, "spin": spin,
    "dive": dive, "hurdle": hurdle, "wall_jump": wall_jump, "fence_bounce": fence_bounce,
    "tackle_light": tackle_light, "big_hit_monster": big_hit_monster, "hit_thud": hit_thud,
    "stumble": stumble, "tackle_whiff": tackle_whiff,
    "footstep_turf": footstep_turf, "land_turf": land_turf, "wall_touch": wall_touch,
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
