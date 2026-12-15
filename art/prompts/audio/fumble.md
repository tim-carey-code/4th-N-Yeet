# SFX: `fumble`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/fumble.wav` — cue `fumble` in
  `data/audio/sfx_catalog.tres`; The ball comes loose (Ball.fumbled).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 684782413

## Prompt

A fumble: the ball knocked out and hitting turf twice more, bounces getting shorter, a scramble scuff underneath, 0.42 s.

## Chosen output

`assets/audio/sfx/fumble.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
