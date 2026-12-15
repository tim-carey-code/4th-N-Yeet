#!/usr/bin/env python3
"""Builds the #250 SFX set into assets/audio/sfx/ (and logs it in art/prompts/audio/).

Issue #250 replaces the #131/#247/#471/#249 sine-and-noise placeholder WAVs with
sounds built for the Haymaker arcade feel: layered, punchy and loud. Every file
is synthesized by this script — no recordings, no third-party samples, no AI
audio service — so the licence stays "original work, CC0 (own work)". The
per-cue direction (the "prompt"), tool, seed and chosen output are logged to
art/prompts/audio/<cue>.md for the Steam AI disclosure (see .claude/skills/
log-asset-prompt).

    python3 tools/audio/gen_real_sfx.py [output_dir] [--prompts-dir DIR]

Deterministic: every cue gets its own numpy Generator seeded from the cue id,
so a rebuild is byte-identical and one cue can be retuned without shifting the
others. Mono, 16-bit, 44100 Hz WAV (up from the placeholders' 22050 Hz so the
steel-plate UI clicks and the whistle keep their top end). Peaks respect the
#227 guard test: every cue between -6 dBFS (0.5) and the floor, and the cues
that fire in bursts stay at or under 0.3. The crowd bed is crossfade-looped so
AudioService's LOOP_FORWARD wrap is seamless.

Recipe notes, one line per family:
- hits:   pitch-gliding sub thump + pad-crunch noise bursts + slap transient,
          heavier tiers deeper/longer; MONSTER also gets the hit_thud layer.
- metal:  inharmonic decaying partials (struck-plate ratios) + onset tick.
- whoosh: white noise through a time-varying FFT band (overlap-add), arc env.
- crowd:  formant-shaped noise murmur + slow undulation + sparse voice chirps;
          the bed is a seamless loop, reactions are short swells.
"""
import argparse
import sys
import wave
import zlib
from pathlib import Path

import numpy as np

SR = 44100
MASTER_SEED = 0x250FA  # fixed so every rebuild is byte-identical
DEFAULT_OUT = Path(__file__).resolve().parents[2] / "assets/audio/sfx"
DEFAULT_PROMPTS = Path(__file__).resolve().parents[2] / "art/prompts/audio"
DATE = "2026-12-15"


# ---------------------------------------------------------------- primitives

def _nframes(sec: float) -> int:
    return int(round(sec * SR))


def _time(sec: float) -> np.ndarray:
    return np.arange(_nframes(sec)) / SR


def rng_for(name: str) -> np.random.Generator:
    """One seeded Generator per cue: deterministic and rebuild-stable."""
    return np.random.default_rng(MASTER_SEED ^ zlib.crc32(name.encode("utf-8")))


def noise(rng: np.random.Generator, sec: float) -> np.ndarray:
    return rng.standard_normal(_nframes(sec))


def fft_shape(x: np.ndarray, points_db) -> np.ndarray:
    """Filters x through a piecewise-linear dB magnitude curve (log-f interp).

    points_db is [(freq_hz, db), ...] sorted by freq. FFT filtering keeps the
    phase of the noise, which is what makes shaped noise read as a surface
    (turf, pads, crowd) rather than as a tone.
    """
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    lf = np.log2(np.maximum(f, 1.0))
    lx = [np.log2(max(p[0], 1.0)) for p in points_db]
    ly = [p[1] for p in points_db]
    gain = 10.0 ** (np.interp(lf, lx, ly) / 20.0)
    return np.fft.irfft(spec * gain, n)


def band_points(lo: float, hi: float, skirt_db: float = -34.0):
    """A smooth band-pass magnitude curve with soft skirts."""
    nyq = SR * 0.47
    lo = float(np.clip(lo, 18.0, nyq * 0.5))
    hi = float(np.clip(hi, lo * 1.2, nyq))
    mid = float(np.sqrt(lo * hi))
    return [(10.0, skirt_db - 36.0), (lo * 0.55, skirt_db), (lo, -1.0),
            (mid, 0.0), (hi, -1.0), (min(hi * 1.9, nyq), skirt_db),
            (nyq, skirt_db - 30.0)]


def moving_band(x: np.ndarray, points_fn) -> np.ndarray:
    """Time-varying FFT band filtering with Hann overlap-add.

    points_fn(t_seconds) returns the magnitude curve for that instant, which is
    what gives whooshes their travel (a band that slides up or down the
    spectrum) instead of a static filtered hiss.

    The input is padded by a hop on both sides so every output sample is
    covered by two full windows. Without the pad, the first and last half-frame
    divide by a single window's weight, which amplifies the boundary by 1/win —
    a spike at the very start of the sound (this crushed crowd_boo until it was
    fixed).
    """
    frame = 1024
    hop = frame // 2
    win = np.hanning(frame)
    pad = hop
    xp = np.pad(x, (pad, pad + frame))
    total = len(xp)
    acc = np.zeros(total + frame)
    weight = np.zeros(total + frame)
    pos = 0
    while pos + frame <= total:
        seg = xp[pos:pos + frame]
        shaped = fft_shape(seg * win, points_fn((pos - pad) / SR))
        acc[pos:pos + frame] += shaped * win
        weight[pos:pos + frame] += win * win
        pos += hop
    body = acc[:total] / np.maximum(weight[:total], 1e-9)
    return body[pad:pad + len(x)]


def exp_env(sec: float, tau: float, attack_s: float = 0.0) -> np.ndarray:
    t = _time(sec)
    env = np.exp(-t / max(tau, 1e-4))
    if attack_s > 0.0:
        a = _nframes(attack_s)
        env[:a] *= np.linspace(0.0, 1.0, a)
    return env


def curve_env(points, sec: float) -> np.ndarray:
    """Linear-interpolated amplitude envelope from [(t_s, gain), ...]."""
    t = _time(sec)
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def freq_glide(f_hi: float, f_lo: float, sec: float, tau: float) -> np.ndarray:
    """Exponential pitch drop (the body of every impact thump)."""
    t = _time(sec)
    return f_lo + (f_hi - f_lo) * np.exp(-t / max(tau, 1e-4))


def tone(freq_curve, sec: float, phase0: float = 0.0) -> np.ndarray:
    """Exact-phase sine of a per-sample frequency curve (no sweep aliasing)."""
    n = _nframes(sec)
    fc = np.broadcast_to(np.asarray(freq_curve, dtype=float), (n,))
    phase = 2.0 * np.pi * np.cumsum(fc) / SR + phase0
    return np.sin(phase)


def soft_clip(x: np.ndarray, drive: float = 1.6) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def thump(f_hi: float, f_lo: float, sec: float, tau: float,
          attack_s: float = 0.002, drive: float = 1.6) -> np.ndarray:
    """The low body of an impact: a sine that drops in pitch as it decays."""
    x = tone(freq_glide(f_hi, f_lo, sec, tau * 0.45), sec)
    return soft_clip(x * exp_env(sec, tau, attack_s), drive)


def noise_burst(rng: np.random.Generator, sec: float, lo: float, hi: float,
                tau: float, attack_s: float = 0.0015) -> np.ndarray:
    x = fft_shape(noise(rng, sec), band_points(lo, hi))
    return x * exp_env(sec, tau, attack_s)


def click(rng: np.random.Generator, sec: float = 0.006, lo: float = 900.0,
          hi: float = 8000.0) -> np.ndarray:
    """A 2-6 ms broadband transient; the 'stick' in every impact."""
    return noise_burst(rng, sec, lo, hi, sec * 0.45, attack_s=0.0003)


def plate(f0: float, sec: float, taus, rng: np.random.Generator,
          ratios=(1.0, 2.71, 4.16, 5.42, 6.79, 8.15),
          amps=(1.0, 0.62, 0.44, 0.3, 0.2, 0.13), tick_level: float = 0.35,
          bend_per_s: float = 0.0) -> np.ndarray:
    """A struck metal plate: inharmonic decaying partials + onset tick.

    The ratios are close to a flat plate's modes (never harmonic), which is why
    steel-plate UI clicks read as metal instead of as a marimba. bend_per_s
    detunes the whole strike linearly (the ui_cancel 'flex').
    """
    n = _nframes(sec)
    t = np.arange(n) / SR
    out = np.zeros(n)
    fc = f0 * (1.0 + bend_per_s * t)
    for r, a, tau in zip(ratios, amps, taus):
        out += a * np.exp(-t / tau) * tone(fc * r, sec)
    tick = click(rng, min(0.004, sec), 1500.0, 9000.0)
    tk = len(tick)
    out[:tk] += tick_level * tick * np.exp(-np.arange(tk) / 0.004)
    return out


def saw_stack(f_curve, sec: float, harmonics: int = 12, detunes=(1.0,)) -> np.ndarray:
    """Band-limited saw-ish stack (1/n amps) for the score horn."""
    out = np.zeros(_nframes(sec))
    for d in detunes:
        for h in range(1, harmonics + 1):
            out += tone(np.asarray(f_curve, dtype=float) * h * d, sec) / h
    return out / (len(detunes) * 1.6)


def place(dst: np.ndarray, src: np.ndarray, at_s: float, gain: float = 1.0) -> np.ndarray:
    i = _nframes(at_s)
    end = min(i + len(src), len(dst))
    dst[i:end] += src[:end - i] * gain
    return dst


def trim_tail(x: np.ndarray, rel: float = 1e-3) -> np.ndarray:
    peak = np.max(np.abs(x))
    if peak <= 0.0:
        return x
    quiet = np.abs(x) < rel * peak
    if quiet[-1] and quiet.any():
        # Last index above the floor, plus one sample of margin.
        last = len(x) - np.argmax(quiet[::-1])
        return x[:min(len(x), max(last + 2, 64))]
    return x


def fade_edges(x: np.ndarray, in_ms: float = 1.5, out_ms: float = 6.0) -> np.ndarray:
    a = max(2, _nframes(in_ms / 1000.0))
    b = max(2, _nframes(out_ms / 1000.0))
    if len(x) > a + b:
        x[:a] *= np.linspace(0.0, 1.0, a)
        x[-b:] *= np.linspace(1.0, 0.0, b)
    return x


def make_loop_seamless(x: np.ndarray, tail_s: float = 0.4) -> np.ndarray:
    """Crossfades a loop's head against extra continuation material.

    x is the cue generated L + tail long. The output keeps the first L samples,
    with the head blended from the continuation (x[L + t]) into the head
    (x[t]). At the wrap the last played sample is x[L - 1] and the next is
    x[L] — a natural continuation — so LOOP_FORWARD never clicks, whatever the
    murmur was doing when the buffer ends.
    """
    tail = min(_nframes(tail_s), (len(x) - 1) // 2)
    if tail < 8:
        return x
    length = len(x) - tail
    y = x[:length].copy()
    ramp = np.linspace(0.0, 1.0, tail)
    y[:tail] = x[length:length + tail] * (1.0 - ramp) + x[:tail] * ramp
    return y


def write_wav(path: Path, x: np.ndarray, peak: float, loop: bool = False) -> None:
    x = np.asarray(x, dtype=np.float64)
    x = x - np.mean(x)  # no DC offset
    x = trim_tail(x) if not loop else x
    x = x * (peak / max(np.max(np.abs(x)), 1e-9))
    # The lead-in silence lets the fade-in finish before the sound starts, so
    # onsets that peak in the first millisecond (the snap, the UI ticks) keep
    # their full transient instead of being faded down.
    lead = np.zeros(_nframes(0.0025))
    x = np.concatenate([lead * np.linspace(0.0, 1.0, len(lead)), x])
    x = fade_edges(x, in_ms=0.0, out_ms=6.0)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ------------------------------------------------------------ crowd kitchen

def murmur(rng: np.random.Generator, sec: float, bright: float = 1.0) -> np.ndarray:
    """The crowd's continuous voice: formant-shaped noise, slowly undulating."""
    x = fft_shape(noise(rng, sec), [
        (60.0, -26.0), (150.0, -16.0), (300.0, -6.0), (500.0, 0.0),
        (900.0, -3.0 * bright), (1600.0, -10.0 * bright),
        (3000.0, -22.0 * bright), (6000.0, -42.0 * bright),
        (12000.0, -60.0 * bright)])
    # Slow swell: two uncorrelated LFOs, ~0.5 Hz and ~1.7 Hz.
    lfo = fft_shape(noise(rng, sec), [(1.0, 0.0), (0.6, 0.0), (3.0, -14.0), (8.0, -30.0)])
    lfo = lfo / (np.max(np.abs(lfo)) + 1e-9)
    shimmer = fft_shape(noise(rng, sec), [(4.0, 0.0), (9.0, -10.0), (20.0, -26.0)])
    shimmer = shimmer / (np.max(np.abs(shimmer)) + 1e-9)
    return x * (0.82 + 0.18 * lfo + 0.06 * shimmer)


def voice_chirp(rng: np.random.Generator, sec: float, center: float,
                spread: float = 240.0) -> np.ndarray:
    x = fft_shape(noise(rng, sec), band_points(center - spread, center + spread))
    return x * exp_env(sec, sec * 0.38, attack_s=sec * 0.25)


def crowd_texture(rng: np.random.Generator, sec: float, chirps_per_s: float,
                  level: float = 0.09) -> np.ndarray:
    """Sparse individual voices over the murmur: short band-limited puffs."""
    out = np.zeros(_nframes(sec))
    for _ in range(int(sec * chirps_per_s)):
        dur = rng.uniform(0.10, 0.30)
        center = rng.uniform(330.0, 950.0)
        place(out, voice_chirp(rng, dur, center, rng.uniform(120.0, 380.0)),
              at_s=rng.uniform(0.0, max(sec - dur, 0.0)), gain=level)
    return out


# ------------------------------------------------------------- cue builders
# Every builder takes its cue's own seeded rng and returns float mono at any
# level; write_wav() normalizes to the cue's peak and fades the edges.

def c_whistle(rng):
    """Pea whistle blast: 2.15 kHz carrier, the pea trilling ~27 Hz, breathy."""
    sec = 0.75
    t = _time(sec)
    rate = 27.0 + 2.0 * np.cumsum(rng.standard_normal(len(t))) / len(t) * 8.0
    trill_phase = 2.0 * np.pi * np.cumsum(rate) / SR
    am = 0.34 + 0.66 * np.abs(np.sin(trill_phase)) ** 0.7
    drift = 1.0 + 0.012 * np.cumsum(rng.standard_normal(len(t))) / np.sqrt(len(t))
    carrier = tone(2150.0 * drift * (1.0 + 0.05 * np.sin(trill_phase / 2.0)), sec)
    body = plate(2150.0 * 1.31, 0.08, [0.05, 0.03, 0.02], rng)  # metal body ping
    breath = fft_shape(noise(rng, sec), band_points(1400.0, 5200.0))
    env = curve_env([(0.0, 0.0), (0.012, 1.0), (0.55, 0.95), (0.66, 0.8),
                     (0.72, 0.0)], sec)
    x = carrier * am + 0.5 * breath * am + 0.4 * np.abs(np.sin(trill_phase)) * breath
    out = np.zeros(_nframes(sec))
    place(out, body, 0.0, 0.25)
    return (x * env + out)


def c_snap(rng):
    """Ball snap: leather pop — hard click, low slap, one glove squeak."""
    sec = 0.24
    out = np.zeros(_nframes(sec))
    place(out, click(rng, 0.005, 700.0, 9000.0), 0.0, 0.9)
    place(out, thump(150.0, 60.0, 0.14, 0.055), 0.0, 1.0)
    place(out, noise_burst(rng, 0.09, 250.0, 1200.0, 0.03), 0.004, 0.55)
    squeak = tone(freq_glide(1750.0, 1150.0, 0.035, 0.02), 0.035)
    place(out, squeak * exp_env(0.035, 0.012), 0.012, 0.18)
    return out


def c_throw(rng):
    """Pass leaves the hand: flick, then a whoosh that climbs the spectrum."""
    sec = 0.40
    n = _nframes(sec)
    w = noise(rng, sec)
    def pts(t):
        c = 500.0 + (1900.0 - 500.0) * (t / sec) ** 1.2
        return band_points(c * 0.62, c * 1.5)
    whoosh = moving_band(w, pts)
    env = curve_env([(0.0, 0.0), (0.05, 0.35), (0.16, 1.0), (0.30, 0.55),
                     (0.40, 0.0)], sec)
    out = whoosh * env
    place(out, fft_shape(noise(rng, 0.012), band_points(2000.0, 6500.0))
          * exp_env(0.012, 0.005), 0.0, 0.35)
    return out


def c_catch(rng):
    """Leather into gloves: mid thump, pad catch, tiny glove squeak."""
    sec = 0.24
    out = np.zeros(_nframes(sec))
    place(out, click(rng, 0.004, 800.0, 7500.0), 0.0, 0.55)
    place(out, thump(150.0, 75.0, 0.12, 0.05), 0.0, 1.0)
    place(out, noise_burst(rng, 0.09, 350.0, 1400.0, 0.045), 0.006, 0.7)
    squeak = tone(freq_glide(900.0, 700.0, 0.02, 0.01), 0.02)
    place(out, squeak * exp_env(0.02, 0.008), 0.025, 0.12)
    return out


def _pad_crunch(rng, bursts, sec_span, lo=350.0, hi=2200.0):
    out = np.zeros(_nframes(sec_span))
    for at, gain, dur, tau in bursts:
        place(out, noise_burst(rng, dur, lo, hi, tau), at, gain)
    return out


def c_tackle_light(rng):
    """LIGHT tier: a soft pad tap with cloth, no anger."""
    sec = 0.30
    out = np.zeros(_nframes(sec))
    place(out, thump(130.0, 70.0, 0.10, 0.045), 0.0, 0.85)
    place(out, noise_burst(rng, 0.11, 300.0, 1600.0, 0.035), 0.004, 0.6)
    place(out, click(rng, 0.004, 900.0, 6000.0), 0.0, 0.3)
    return out


def c_tackle(rng):
    """SOLID tier: shoulder pads meet — slap, crunch, turf scrape."""
    sec = 0.42
    out = np.zeros(_nframes(sec))
    place(out, thump(120.0, 58.0, 0.16, 0.07), 0.0, 1.0)
    place(out, _pad_crunch(rng, [(0.0, 0.8, 0.10, 0.03), (0.012, 0.5, 0.08, 0.025)], 0.3), 0.0)
    place(out, click(rng, 0.005, 800.0, 8000.0), 0.0, 0.6)
    place(out, noise_burst(rng, 0.16, 250.0, 900.0, 0.09), 0.05, 0.3)
    return out


def c_big_hit(rng):
    """HEAVY tier: the big hit — deep body, three crunch layers, room rumble."""
    sec = 0.62
    out = np.zeros(_nframes(sec))
    place(out, thump(105.0, 45.0, 0.26, 0.10, drive=1.9), 0.0, 1.0)
    place(out, _pad_crunch(rng, [(0.0, 0.85, 0.11, 0.03), (0.010, 0.6, 0.09, 0.028),
                                 (0.026, 0.4, 0.08, 0.026)], 0.35), 0.0)
    place(out, fft_shape(noise(rng, 0.008), band_points(1200.0, 4500.0))
          * exp_env(0.008, 0.004), 0.0, 0.55)  # pad slap
    place(out, noise_burst(rng, 0.26, 60.0, 220.0, 0.16), 0.02, 0.4)  # room
    return out


def c_big_hit_monster(rng):
    """MONSTER tier: the haymaker — sub drop, four crunches, long tail."""
    sec = 0.92
    out = np.zeros(_nframes(sec))
    place(out, thump(85.0, 32.0, 0.44, 0.16, drive=2.0), 0.0, 1.0)
    place(out, _pad_crunch(rng, [(0.0, 0.9, 0.12, 0.03), (0.010, 0.65, 0.10, 0.03),
                                 (0.024, 0.45, 0.09, 0.028), (0.045, 0.3, 0.08, 0.025)], 0.4), 0.0)
    place(out, fft_shape(noise(rng, 0.008), band_points(1100.0, 4200.0))
          * exp_env(0.008, 0.004), 0.0, 0.6)
    place(out, noise_burst(rng, 0.4, 55.0, 200.0, 0.22), 0.03, 0.45)
    place(out, noise_burst(rng, 0.2, 220.0, 900.0, 0.09), 0.14, 0.22)  # bodies settle
    return out


def c_hit_thud(rng):
    """Sub-bass layer under the MONSTER hit (catalog plays it with the cue)."""
    sec = 0.50
    x = tone(freq_glide(62.0, 30.0, sec, 0.14), sec)
    return soft_clip(x * exp_env(sec, 0.28, attack_s=0.008), 2.0)


def c_wall_hit(rng):
    """Carrier pinned to a steel wall: plate clang, body thud, scrape down."""
    sec = 0.62
    out = np.zeros(_nframes(sec))
    place(out, plate(310.0, 0.5, [0.09, 0.07, 0.05, 0.04, 0.03], rng), 0.0, 0.6)
    place(out, thump(110.0, 50.0, 0.16, 0.08), 0.0, 0.85)
    n = _nframes(0.25)
    def pts(t):
        c = 600.0 - (600.0 - 250.0) * (t / 0.25)
        return band_points(c * 0.6, c * 1.7)
    place(out, moving_band(noise(rng, 0.25), pts) * exp_env(0.25, 0.09), 0.06, 0.35)
    place(out, click(rng, 0.005, 600.0, 9000.0), 0.0, 0.5)
    return out


def c_score_sting(rng):
    """Street-arcade TD horn: A-major stab, detuned saw chord, final bend."""
    sec = 1.25
    out = np.zeros(_nframes(sec))
    stab = saw_stack(freq_glide(225.0, 218.0, 0.14, 0.08), 0.14,
                     detunes=(1.004, 0.996))
    place(out, stab * curve_env([(0.0, 0.0), (0.008, 1.0), (0.11, 0.9), (0.14, 0.0)], 0.14), 0.0)
    chord_f = np.full(_nframes(1.05), 0.0)
    env = curve_env([(0.0, 0.0), (0.008, 1.0), (0.6, 0.85), (0.9, 0.45), (1.05, 0.0)], 1.05)
    vib = 1.0 + 0.004 * np.sin(2.0 * np.pi * 5.5 * _time(1.05)) \
        * np.clip((_time(1.05) - 0.2) / 0.2, 0.0, 1.0)
    bend = 1.0 - 0.05 * np.clip((_time(1.05) - 0.9) / 0.15, 0.0, 1.0)
    for f, g in [(220.0, 0.9), (277.18, 0.75), (329.63, 0.6), (110.0, 0.5)]:
        place(out, saw_stack(f * vib * bend, 1.05, detunes=(1.003, 0.997))
              * env, 0.16, g)
    return out


def c_crowd_bed(rng):
    """The match-long street-lot crowd: murmur, air, sparse voices. Loops.

    Generates 5.4 s: the first 5.0 s are the loop and the last 0.4 s are the
    continuation material make_loop_seamless() crossfades the head against.
    """
    sec = 5.4
    bed = 0.9 * murmur(rng, sec)
    bed += 0.06 * fft_shape(noise(rng, sec), band_points(2000.0, 6500.0))  # air
    bed += crowd_texture(rng, sec, 2.4, 0.10)
    for _ in range(2):  # distant lone shouts
        dur = rng.uniform(0.3, 0.42)
        place(bed, voice_chirp(rng, dur, rng.uniform(420.0, 760.0), 300.0),
              at_s=rng.uniform(0.3, sec - dur - 0.3), gain=0.16)
    return bed


def c_crowd_cheer(rng):
    """Touchdown roar: bright swell, clapping volley, rising voices."""
    sec = 1.6
    out = 0.95 * murmur(rng, sec, bright=1.35) * curve_env(
        [(0.0, 0.15), (0.18, 1.0), (0.7, 0.95), (1.6, 0.25)], sec)
    out += 0.35 * murmur(rng, sec, bright=1.8) * curve_env(
        [(0.0, 0.0), (0.12, 0.9), (0.9, 0.7), (1.6, 0.1)], sec)
    out += crowd_texture(rng, sec, 6.0, 0.16)
    clap_n, at = 14, 0.0
    while clap_n > 0 and at < 0.75:
        place(out, fft_shape(noise(rng, 0.012), band_points(900.0, 3800.0))
              * exp_env(0.012, 0.005), at, 0.30 * (1.0 - at / 0.9))
        at += rng.uniform(0.09, 0.13)
        clap_n -= 1
    return out


def c_crowd_gasp(rng):
    """The crowd inhales: one sharp rising breath, then a held murmur."""
    sec = 0.70
    out = np.zeros(_nframes(sec))
    inhale = fft_shape(noise(rng, 0.2), band_points(380.0, 1050.0))
    place(out, inhale * curve_env([(0.0, 0.0), (0.03, 1.0), (0.15, 0.5), (0.2, 0.0)], 0.2), 0.0, 0.9)
    out += 0.8 * murmur(rng, sec, bright=0.9) * curve_env(
        [(0.0, 0.45), (0.22, 0.35), (0.32, 0.6), (0.7, 0.5)], sec)
    return out


def c_crowd_boo(rng):
    """The crowd turns: low 'ooo' formant sliding down, slow and heavy."""
    sec = 1.4
    n = _nframes(sec)
    def pts(t):
        c = 430.0 - (430.0 - 240.0) * (t / sec)
        return band_points(c * 0.55, c * 1.35)
    body = moving_band(noise(rng, sec), pts)
    out = body * curve_env([(0.0, 0.2), (0.35, 0.9), (0.8, 0.8), (1.4, 0.15)], sec)
    out += 0.5 * murmur(rng, sec, bright=0.6) * curve_env(
        [(0.0, 0.3), (0.4, 0.8), (1.4, 0.2)], sec)
    out += crowd_texture(rng, sec, 1.8, 0.12)
    return out


def c_fumble(rng):
    """The ball is loose: first hit, two turf bounces, a scramble scuff."""
    sec = 0.42
    out = np.zeros(_nframes(sec))
    place(out, thump(140.0, 70.0, 0.09, 0.045), 0.0, 1.0)
    place(out, click(rng, 0.004, 800.0, 7000.0), 0.0, 0.5)
    place(out, thump(120.0, 65.0, 0.06, 0.035), 0.11, 0.55)
    place(out, thump(130.0, 70.0, 0.05, 0.03), 0.20, 0.4)
    place(out, noise_burst(rng, 0.2, 250.0, 1200.0, 0.09), 0.02, 0.3)
    return out


def c_incomplete(rng):
    """Pass hits the turf: a soft dead thud and a dust puff."""
    sec = 0.30
    out = np.zeros(_nframes(sec))
    place(out, thump(115.0, 60.0, 0.11, 0.06), 0.0, 0.85)
    place(out, noise_burst(rng, 0.08, 200.0, 900.0, 0.05), 0.006, 0.5)
    place(out, click(rng, 0.003, 700.0, 5000.0), 0.0, 0.25)
    return out


def c_lateral(rng):
    """A lateral tossed off: quick leather tap and a short toss swish."""
    sec = 0.25
    out = np.zeros(_nframes(sec))
    place(out, thump(160.0, 90.0, 0.06, 0.03), 0.0, 0.75)
    place(out, click(rng, 0.003, 900.0, 6000.0), 0.0, 0.4)
    w = noise(rng, 0.09)
    def pts(t):
        c = 800.0 + (2200.0 - 800.0) * (t / 0.09)
        return band_points(c * 0.6, c * 1.6)
    place(out, moving_band(w, pts) * curve_env([(0.0, 0.0), (0.02, 1.0), (0.09, 0.0)], 0.09), 0.03, 0.5)
    return out


def c_block_hit(rng):
    """Line engage: one soft pad pop (cooldowns keep the snap from bursting)."""
    sec = 0.16
    out = np.zeros(_nframes(sec))
    place(out, thump(180.0, 90.0, 0.05, 0.03), 0.0, 0.75)
    place(out, noise_burst(rng, 0.05, 500.0, 2200.0, 0.02), 0.004, 0.6)
    place(out, click(rng, 0.003, 900.0, 6000.0), 0.0, 0.3)
    return out


def c_move_beat(rng):
    """A move beats the tackle: swish with a snappy cut at the top."""
    sec = 0.30
    w = noise(rng, sec)
    def pts(t):
        c = 600.0 + (2400.0 - 600.0) * (t / sec)
        return band_points(c * 0.55, c * 1.5)
    out = moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.06, 0.9), (0.15, 1.0), (0.30, 0.0)], sec)
    place(out, fft_shape(noise(rng, 0.005), band_points(3000.0, 8000.0))
          * exp_env(0.005, 0.002), 0.115, 0.6)
    return out


def c_juke(rng):
    """A juke: one plant scuff and a short sideways swish."""
    sec = 0.20
    out = np.zeros(_nframes(sec))
    place(out, noise_burst(rng, 0.09, 300.0, 1400.0, 0.04, attack_s=0.006), 0.0, 0.85)
    w = noise(rng, 0.07)
    def pts(t):
        c = 900.0 + (1800.0 - 900.0) * (t / 0.07)
        return band_points(c * 0.6, c * 1.6)
    place(out, moving_band(w, pts) * exp_env(0.07, 0.03), 0.06, 0.45)
    return out


def c_spin(rng):
    """A spin: two swishes chasing each other around the body."""
    sec = 0.34
    out = np.zeros(_nframes(sec))
    w = noise(rng, sec)
    def pts(t):
        c = 500.0 + (1600.0 - 500.0) * min(t / 0.15, 1.0) \
            + (700.0 - 1600.0) * max((t - 0.15) / 0.19, 0.0)
        return band_points(c * 0.55, c * 1.55)
    out += moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.10, 0.9), (0.17, 0.7), (0.26, 0.9), (0.34, 0.0)], sec)
    place(out, noise_burst(rng, 0.04, 400.0, 1600.0, 0.02), 0.13, 0.4)
    return out


def c_dive(rng):
    """A dive: body hit, then turf sliding away with crumbling grit."""
    sec = 0.55
    out = np.zeros(_nframes(sec))
    place(out, thump(120.0, 65.0, 0.10, 0.05), 0.0, 0.8)
    w = noise(rng, sec)
    def pts(t):
        c = 700.0 - (700.0 - 300.0) * min(t / 0.45, 1.0)
        return band_points(c * 0.6, c * 1.9)
    out += moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.04, 0.9), (0.30, 0.8), (0.55, 0.0)], sec)
    for at in (0.10, 0.19, 0.30):  # grit ticks as the body slides
        place(out, noise_burst(rng, 0.02, 1500.0, 5000.0, 0.008), at, 0.18)
    return out


def c_hurdle(rng):
    """A hurdle: rising leap whoosh and a light plant at the top."""
    sec = 0.30
    w = noise(rng, sec)
    def pts(t):
        c = 400.0 + (1600.0 - 400.0) * (t / sec) ** 0.9
        return band_points(c * 0.6, c * 1.6)
    out = moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.10, 0.8), (0.20, 1.0), (0.30, 0.1)], sec)
    place(out, noise_burst(rng, 0.05, 300.0, 1300.0, 0.025), 0.22, 0.35)
    return out


def c_wall_jump(rng):
    """A wall jump: foot kick, wall scuff, spring swish off the steel."""
    sec = 0.30
    out = np.zeros(_nframes(sec))
    place(out, thump(150.0, 70.0, 0.08, 0.045), 0.0, 0.7)
    place(out, noise_burst(rng, 0.09, 300.0, 1200.0, 0.05), 0.01, 0.5)
    w = noise(rng, 0.12)
    def pts(t):
        c = 1200.0 + (2600.0 - 1200.0) * (t / 0.12)
        return band_points(c * 0.6, c * 1.6)
    place(out, moving_band(w, pts) * curve_env([(0.0, 0.0), (0.03, 1.0), (0.12, 0.0)], 0.12), 0.05, 0.5)
    return out


def c_fence_bounce(rng):
    """Chain-link catches a body: low thunk, then the whole fence rattles."""
    sec = 0.55
    out = np.zeros(_nframes(sec))
    place(out, thump(200.0, 120.0, 0.07, 0.04), 0.0, 0.55)
    buzz = fft_shape(noise(rng, sec), band_points(1800.0, 4200.0))
    buzz *= (0.55 + 0.45 * np.abs(np.sin(2.0 * np.pi * 28.0 * _time(sec))))
    out += buzz * exp_env(sec, 0.12, attack_s=0.004) * 0.6
    for _ in range(11):  # wire dings, dense at first then sparse
        at = rng.uniform(0.0, 0.34)
        f = rng.uniform(1900.0, 3200.0)
        place(out, plate(f, 0.06, [rng.uniform(0.018, 0.042)], rng,
                         ratios=(1.0, 2.1), amps=(1.0, 0.4), tick_level=0.0),
              at, 0.5 * (1.0 - at / 0.45))
    return out


def c_stumble(rng):
    """A stumble: turf scuff, fabric rustle, a small settle."""
    sec = 0.28
    out = np.zeros(_nframes(sec))
    place(out, noise_burst(rng, 0.12, 250.0, 1200.0, 0.07, attack_s=0.006), 0.0, 0.85)
    for at, g in ((0.04, 0.35), (0.10, 0.3)):
        place(out, noise_burst(rng, 0.06, 1200.0, 3000.0, 0.025), at, g)
    place(out, thump(110.0, 60.0, 0.07, 0.04), 0.16, 0.5)
    return out


def c_tackle_whiff(rng):
    """A missed tackle: pure air, a swish that ends in nothing."""
    sec = 0.30
    w = noise(rng, sec)
    def pts(t):
        c = 700.0 + (2600.0 - 700.0) * (t / sec)
        return band_points(c * 0.55, c * 1.4)
    return moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.08, 0.7), (0.16, 1.0), (0.30, 0.0)], sec)


def c_footstep_turf(rng):
    """One cleat plant: short scuff with a little turf rip."""
    sec = 0.12
    out = np.zeros(_nframes(sec))
    place(out, noise_burst(rng, 0.07, 250.0, 2000.0, 0.022, attack_s=0.003), 0.0, 1.0)
    place(out, 0.4 * noise_burst(rng, 0.02, 2000.0, 6000.0, 0.006), 0.004)
    return out


def c_land_turf(rng):
    """A runner lands: two quick turf impacts."""
    sec = 0.22
    out = np.zeros(_nframes(sec))
    place(out, thump(130.0, 65.0, 0.07, 0.045), 0.0, 0.9)
    place(out, noise_burst(rng, 0.06, 250.0, 1400.0, 0.03), 0.004, 0.5)
    place(out, thump(120.0, 70.0, 0.05, 0.035), 0.065, 0.5)
    place(out, noise_burst(rng, 0.05, 300.0, 1600.0, 0.025), 0.07, 0.35)
    return out


def c_wall_touch(rng):
    """Hands meet the wall on a wall run or catch: soft scuff, faint tick."""
    sec = 0.14
    out = np.zeros(_nframes(sec))
    place(out, noise_burst(rng, 0.07, 300.0, 1500.0, 0.04, attack_s=0.004), 0.0, 0.8)
    place(out, plate(2600.0, 0.03, [0.012], rng, ratios=(1.0,), amps=(1.0,),
                     tick_level=0.0), 0.0, 0.2)
    return out


def c_turbo(rng):
    """Turbo spools up: rising whoosh with a faint low takeoff."""
    sec = 0.55
    w = noise(rng, sec)
    def pts(t):
        c = 260.0 + (2500.0 - 260.0) * (t / sec) ** 0.85
        return band_points(c * 0.55, c * 1.5)
    out = moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.07, 0.5), (0.30, 1.0), (0.42, 0.8), (0.55, 0.0)], sec)
    place(out, tone(freq_glide(58.0, 44.0, 0.09, 0.05), 0.09)
          * exp_env(0.09, 0.05, attack_s=0.004), 0.0, 0.3)
    out += 0.12 * tone(np.linspace(340.0, 900.0, _nframes(sec)), sec) \
        * curve_env([(0.0, 0.0), (0.10, 0.6), (0.45, 0.8), (0.55, 0.0)], sec)
    return out


def c_ui_focus(rng):
    """Steel-plate UI: a small high plate tick as focus lands."""
    return plate(2100.0, 0.09, [0.028, 0.02, 0.014, 0.01], rng)


def c_ui_confirm(rng):
    """Steel-plate UI: a solid plate clunk with a low body underneath."""
    sec = 0.16
    out = plate(980.0, 0.14, [0.06, 0.045, 0.032, 0.022, 0.015], rng)
    place(out, thump(210.0, 150.0, 0.06, 0.035), 0.0, 0.5)
    return out


def c_ui_cancel(rng):
    """Steel-plate UI: a plate that flexes down, then a muted second hit."""
    sec = 0.15
    out = plate(1300.0, 0.10, [0.045, 0.034, 0.024, 0.016], rng, bend_per_s=-3.0)
    place(out, plate(1000.0, 0.06, [0.022, 0.016, 0.011], rng), 0.055, 0.5)
    return out


def c_audible_chime(rng):
    """Audible called: two steel plates an interval apart, quick ring."""
    sec = 0.28
    out = plate(1560.0, 0.24, [0.12, 0.09, 0.06, 0.04], rng)
    place(out, plate(2080.0, 0.20, [0.10, 0.075, 0.05, 0.032], rng), 0.055, 0.75)
    return out


def c_play_clock_tick(rng):
    """Play clock: a dry high tick, all attack and no tail."""
    out = plate(2600.0, 0.055, [0.012, 0.008, 0.005], rng)
    place(out, click(rng, 0.003, 1200.0, 7000.0), 0.0, 0.5)
    return out


def c_yeet_cash_in(rng):
    """Yeet Meter cash-in: sub drop, steel plate cascade, rising shimmer."""
    sec = 0.60
    out = np.zeros(_nframes(sec))
    place(out, thump(70.0, 34.0, 0.30, 0.18, drive=2.0), 0.0, 0.75)
    place(out, plate(720.0, 0.45, [0.22, 0.16, 0.11, 0.07], rng), 0.0, 0.5)
    place(out, plate(1080.0, 0.38, [0.18, 0.13, 0.09], rng), 0.07, 0.42)
    place(out, plate(1620.0, 0.30, [0.14, 0.10, 0.07], rng), 0.14, 0.36)
    w = noise(rng, 0.40)
    def pts(t):
        c = 800.0 + (5200.0 - 800.0) * (t / 0.40)
        return band_points(c * 0.55, c * 1.5)
    place(out, moving_band(w, pts) * curve_env(
        [(0.0, 0.0), (0.30, 0.9), (0.40, 0.0)], 0.40), 0.02, 0.35)
    return out


# ------------------------------------------------------------------- cues
# peak: file peak (linear). The #227 guard test allows 0.05..0.5 for every cue
# and 0.3 for the cues that fire in bursts; the mix then lives in the catalog
# levels and the Master limiter.

CUES = [
    dict(id="whistle", peak=0.50, build=c_whistle, loop=False,
         use="The play is dead (Events.match_phase_changed into WHISTLE)",
         prompt="A referee's pea whistle blown hard on an outdoor street lot: "
                "a bright 2.1-2.2 kHz trill with the pea rattling around 27 Hz "
                "so the tone chops in and out, breathy noise around it, a tiny "
                "metal body ping at the very start, about 0.75 s, firm attack, "
                "clean cut at the end. No music, no voice."),
    dict(id="snap", peak=0.50, build=c_snap, loop=False,
         use="The ball is snapped (into LIVE from PRE_SNAP)",
         prompt="A football snap: leather pop with a hard 5 ms click, a low "
                "150-60 Hz slap under it, a pad puff and one short glove "
                "squeak, all inside 0.24 s. Punchy, dry, no tail."),
    dict(id="throw", peak=0.45, build=c_throw, loop=False,
         use="A pass or throw-away leaves the QB (Ball.thrown/thrown_away)",
         prompt="A ball release: a tiny flick at the fingertips, then a whoosh "
                "that climbs from 500 Hz to about 2 kHz as the ball leaves, "
                "0.4 s, arc-shaped, airy and fast."),
    dict(id="catch", peak=0.50, build=c_catch, loop=False,
         use="A catch, wall catch, interception or lateral catch (Ball.caught and friends)",
         prompt="A catch into gloves: leather-on-pad thump around 150-75 Hz, "
                "a pad-catch noise burst, one tiny glove squeak, 0.24 s, "
                "solid but not harsh."),
    dict(id="tackle_light", peak=0.45, build=c_tackle_light, loop=False,
         use="A LIGHT hit: a tap wrap (Tackle.hit_landed, tier LIGHT)",
         prompt="The lightest hit tier: a soft shoulder-pad tap, a low 130-70 "
                "Hz body, cloth noise, no anger, 0.3 s. Clearly smaller than "
                "the SOLID tackle."),
    dict(id="tackle", peak=0.50, build=c_tackle, loop=False,
         use="A SOLID hit: the middle wrap/hit tier, also a wall pin's down",
         prompt="A solid street-football tackle: pads meeting with a slap, a "
                "120-58 Hz body drop, two crunch layers and a turf scrape, "
                "0.42 s. Reads as a real shoulder hit, not a drum."),
    dict(id="big_hit", peak=0.50, build=c_big_hit, loop=False,
         use="A HEAVY hit (Tackle.hit_landed, tier HEAVY)",
         prompt="A big hit, tier 3: deeper 105-45 Hz body with soft drive, "
                "three pad-crunch layers, a bright pad slap transient and a "
                "short room rumble, 0.62 s. Loud and heavy but clean."),
    dict(id="big_hit_monster", peak=0.50, build=c_big_hit_monster, loop=False,
         use="A MONSTER hit (Tackle.hit_landed, tier MONSTER)",
         prompt="The monster haymaker: an 85-32 Hz sub drop under four crunch "
                "layers and a slap, bodies settling at the end, 0.92 s. The "
                "biggest sound in the game; the catalog plays hit_thud with it."),
    dict(id="hit_thud", peak=0.50, build=c_hit_thud, loop=False,
         use="Sub-bass layer under a MONSTER hit (played with big_hit_monster)",
         prompt="A pure sub-bass layer: 62 Hz dropping to 30 Hz, slow soft "
                "attack, 0.5 s, almost no mid or top. Felt more than heard."),
    dict(id="wall_hit", peak=0.50, build=c_wall_hit, loop=False,
         use="Carrier pinned against a wall (Tackle.wall_pinned)",
         prompt="A body slammed into a steel wall: a 310 Hz struck-plate clang "
                "with inharmonic ring, a 110-50 Hz body thud, a scrape sliding "
                "down the metal and a hard click, 0.62 s."),
    dict(id="score_sting", peak=0.50, build=c_score_sting, loop=False,
         use="Any score (Events.match_scored)",
         prompt="A street-arcade touchdown horn: one A3 saw stab, then an "
                "A-major chord (A3, C#4, E4) of detuned band-limited saws with "
                "slow vibrato, sub octave underneath, a 5% pitch bend down at "
                "the release, 1.25 s. Bright, brassy, celebratory."),
    dict(id="crowd_bed", peak=0.35, build=c_crowd_bed, loop=True,
         use="Loops from the first play call to the end (Crowd bus)",
         prompt="A seamless outdoor street-lot crowd bed, 5 s loop: murmur "
                "with formants around 500-900 Hz, slow undulation, stadium "
                "air on top, sparse individual voices and two distant shouts. "
                "No music, no applause pattern, must loop with no seam."),
    dict(id="crowd_cheer", peak=0.35, build=c_crowd_cheer, loop=False,
         use="Touchdown, wall catch, first down (MatchCrowd)",
         prompt="A crowd roaring for a touchdown: fast bright swell, a second "
                "brighter layer coming in, a volley of claps for the first "
                "0.7 s and many excited voice chirps, 1.6 s, then settling."),
    dict(id="crowd_gasp", peak=0.35, build=c_crowd_gasp, loop=False,
         use="Interception, forced fumble, big hit, sack (MatchCrowd)",
         prompt="A crowd gasp: one sharp rising inhale around 400-1000 Hz, a "
                "short held lull, then the murmur lifting again, 0.7 s."),
    dict(id="crowd_boo", peak=0.35, build=c_crowd_boo, loop=False,
         use="The human team is intercepted (MatchCrowd)",
         prompt="A crowd booing: a low 'ooo' formant sliding down from 430 to "
                "240 Hz, slow and heavy, a dark murmur under it, sparse low "
                "voices, 1.4 s."),
    dict(id="fumble", peak=0.30, build=c_fumble, loop=False,
         use="The ball comes loose (Ball.fumbled)",
         prompt="A fumble: the ball knocked out and hitting turf twice more, "
                "bounces getting shorter, a scramble scuff underneath, 0.42 s."),
    dict(id="incomplete", peak=0.28, build=c_incomplete, loop=False,
         use="A pass hits the ground or is thrown away (Ball.incomplete)",
         prompt="An incomplete pass: a soft dead thud and a turf dust puff, "
                "0.3 s, noticeably softer than a catch."),
    dict(id="lateral", peak=0.28, build=c_lateral, loop=False,
         use="A lateral leaves the carrier (Ball.lateraled)",
         prompt="A quick lateral toss: a light leather tap and a short rising "
                "swish, 0.25 s."),
    dict(id="block_hit", peak=0.30, build=c_block_hit, loop=False,
         use="A blocker engages a rusher (Blocking.contact_made, cooldown)",
         prompt="A line block: one soft pad pop, mid 180-90 Hz body and a pad "
                "puff, 0.16 s. Deliberately small; it fires at every snap."),
    dict(id="move_beat", peak=0.30, build=c_move_beat, loop=False,
         use="A carrier move beats a tackle (Tackle.move_beat_tackle)",
         prompt="A move-beat: a rising swish with a snappy high cut tick "
                "two-thirds through, 0.3 s. Reads as 'he won that exchange'."),
    dict(id="juke", peak=0.28, build=c_juke, loop=False,
         use="A juke starts (PlayerController.juked)",
         prompt="A juke: one plant scuff and a short sideways swish, 0.2 s, "
                "light and quick."),
    dict(id="spin", peak=0.28, build=c_spin, loop=False,
         use="A spin starts (PlayerController.spun)",
         prompt="A spin move: two swishes chasing each other around the body, "
                "up then back down, with a soft step tick between, 0.34 s."),
    dict(id="dive", peak=0.30, build=c_dive, loop=False,
         use="A dive starts (PlayerController.dove)",
         prompt="A dive: body hits turf, then a long slide with crumbling grit "
                "ticks as he goes, band sliding down from 700 to 300 Hz, "
                "0.55 s."),
    dict(id="hurdle", peak=0.28, build=c_hurdle, loop=False,
         use="A hurdle starts (PlayerController.hurdled)",
         prompt="A hurdle: a rising leap whoosh and a light plant at the top, "
                "0.3 s, airy."),
    dict(id="wall_jump", peak=0.30, build=c_wall_jump, loop=False,
         use="A wall jump kicks off (PlayerController.wall_jumped)",
         prompt="A wall jump: a foot kick, a scuff on the steel and a springy "
                "rising swish off the wall, 0.3 s."),
    dict(id="fence_bounce", peak=0.30, build=c_fence_bounce, loop=False,
         use="A player bounces off a chain-link fence (PlayerController.fence_bounced)",
         prompt="A body bouncing off chain-link: a low fence thunk, a 28 Hz "
                "metallic buzz and about a dozen wire dings rattling out and "
                "fading, 0.55 s. Reads as a chain-link fence, not a bell."),
    dict(id="stumble", peak=0.30, build=c_stumble, loop=False,
         use="A tackler stumbles the carrier (Tackle.tackle_resolved, STUMBLE)",
         prompt="A stumble: a turf scuff, fabric rustles and a small settle "
                "thud, 0.28 s, no big impact."),
    dict(id="tackle_whiff", peak=0.25, build=c_tackle_whiff, loop=False,
         use="A tackle misses (Tackle.tackle_resolved, BROKEN_TACKLE)",
         prompt="A tackle whiff: pure air, a swish that rises and ends in "
                "nothing, 0.3 s, no impact at the end."),
    dict(id="footstep_turf", peak=0.28, build=c_footstep_turf, loop=False,
         use="A foot plants (PlayerVisual.anim_event, cooldown over all runners)",
         prompt="One cleat plant on turf: a very short scuff, a hint of turf "
                "rip, 0.12 s, quiet enough to layer fourteen runners."),
    dict(id="land_turf", peak=0.30, build=c_land_turf, loop=False,
         use="A runner touches down (PlayerVisual.anim_event, land)",
         prompt="A runner landing: two quick turf impacts 65 ms apart, body "
                "and scuff, 0.22 s."),
    dict(id="wall_touch", peak=0.28, build=c_wall_touch, loop=False,
         use="A wall run or wall catch begins (PlayerVisual.anim_event, wall_touch)",
         prompt="Hands meeting a steel wall: a soft scuff and one faint metal "
                "tick, 0.14 s."),
    dict(id="ui_focus", peak=0.20, build=c_ui_focus, loop=False,
         use="Focus enters a menu or play-picker button (UI bus)",
         prompt="A steel-plate UI focus tick: a small high plate at 2.1 kHz "
                "with inharmonic partials and an onset tick, 0.09 s, light "
                "and dry."),
    dict(id="ui_confirm", peak=0.30, build=c_ui_confirm, loop=False,
         use="The player presses a menu button or picks a play (UI bus)",
         prompt="A steel-plate UI confirm: a solid plate clunk at 980 Hz with "
                "a low 210-150 Hz body under it, 0.16 s. Metal, decisive."),
    dict(id="ui_cancel", peak=0.30, build=c_ui_cancel, loop=False,
         use="The player backs out of a menu or the audible strip (UI bus)",
         prompt="A steel-plate UI cancel: a plate that flexes downward in "
                "pitch and a muted second hit a moment later, 0.15 s."),
    dict(id="audible_chime", peak=0.30, build=c_audible_chime, loop=False,
         use="The player changes the pre-snap call or flips a play (UI bus)",
         prompt="An audible chime on steel: two plates an interval apart "
                "(about a fourth), quick ring, 0.28 s. Signals a change, not "
                "a confirmation."),
    dict(id="play_clock_tick", peak=0.20, build=c_play_clock_tick, loop=False,
         use="The play clock reaches each displayed second from 5 to 1 (UI bus)",
         prompt="A play-clock tick: a dry high steel tick, all attack and no "
                "tail, 0.06 s."),
    dict(id="yeet_cash_in", peak=0.50, build=c_yeet_cash_in, loop=False,
         use="Events.yeet_meter_activated fires (UI bus)",
         prompt="The Yeet Meter cash-in: a sub drop under a cascade of three "
                "steel plates rising in pitch and a shimmer that sweeps up to "
                "5 kHz, 0.6 s. Big, arcade, cash-register-meets-metal."),
    dict(id="turbo", peak=0.30, build=c_turbo, loop=False,
         use="Turbo starts on a runner (new in #250, MatchSfx polls the body)",
         prompt="Turbo spooling up: a whoosh whose band climbs from 260 Hz to "
                "2.5 kHz with a faint low takeoff under it and a subtle "
                "rising tone inside the noise, 0.55 s. Motion, not a jet."),
]


def write_prompt_logs(prompts_dir: Path) -> None:
    prompts_dir.mkdir(parents=True, exist_ok=True)
    for cue in CUES:
        name = cue["id"]
        seed = MASTER_SEED ^ zlib.crc32(name.encode("utf-8"))
        (prompts_dir / f"{name}.md").write_text(
            f"""# SFX: `{name}`

- **Date:** {DATE}
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/{name}.wav` — cue `{name}` in
  `data/audio/sfx_catalog.tres`; {cue['use']}.
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** {seed}

## Prompt

{cue['prompt']}

## Chosen output

`assets/audio/sfx/{name}.wav` (mono 16-bit 44.1 kHz, peak {20 * np.log10(cue['peak']):.1f} dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
""", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output_dir", nargs="?", default=str(DEFAULT_OUT))
    ap.add_argument("--prompts-dir", default=str(DEFAULT_PROMPTS))
    ap.add_argument("--no-prompts", action="store_true",
                    help="build WAVs only, skip the art/prompts/audio logs")
    args = ap.parse_args()

    out = Path(args.output_dir)
    out.mkdir(parents=True, exist_ok=True)
    for cue in CUES:
        rng = rng_for(cue["id"])
        x = cue["build"](rng)
        if cue["loop"]:
            x = make_loop_seamless(x)
        write_wav(out / f"{cue['id']}.wav", x, cue["peak"], loop=cue["loop"])
        print(f"{cue['id']:>18}.wav  {len(x) / SR:5.2f} s  "
              f"peak {20 * np.log10(cue['peak']):5.1f} dBFS")
    if not args.no_prompts:
        write_prompt_logs(Path(args.prompts_dir))
        print(f"prompt logs: {args.prompts_dir} ({len(CUES)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
