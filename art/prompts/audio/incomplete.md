# SFX: `incomplete`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/incomplete.wav` — cue `incomplete` in
  `data/audio/sfx_catalog.tres`; A pass hits the ground or is thrown away (Ball.incomplete).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2107523658

## Prompt

An incomplete pass: a soft dead thud and a turf dust puff, 0.3 s, noticeably softer than a catch.

## Chosen output

`assets/audio/sfx/incomplete.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
