# SFX: `throw`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/throw.wav` — cue `throw` in
  `data/audio/sfx_catalog.tres`; A pass or throw-away leaves the QB (Ball.thrown/thrown_away).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1334907341

## Prompt

A ball release: a tiny flick at the fingertips, then a whoosh that climbs from 500 Hz to about 2 kHz as the ball leaves, 0.4 s, arc-shaped, airy and fast.

## Chosen output

`assets/audio/sfx/throw.wav` (mono 16-bit 44.1 kHz, peak -6.9 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
