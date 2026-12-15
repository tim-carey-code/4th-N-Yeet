# SFX: `lateral`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/lateral.wav` — cue `lateral` in
  `data/audio/sfx_catalog.tres`; A lateral leaves the carrier (Ball.lateraled).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2112749439

## Prompt

A quick lateral toss: a light leather tap and a short rising swish, 0.25 s.

## Chosen output

`assets/audio/sfx/lateral.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
