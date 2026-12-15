# SFX: `catch`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/catch.wav` — cue `catch` in
  `data/audio/sfx_catalog.tres`; A catch, wall catch, interception or lateral catch (Ball.caught and friends).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3312003998

## Prompt

A catch into gloves: leather-on-pad thump around 150-75 Hz, a pad-catch noise burst, one tiny glove squeak, 0.24 s, solid but not harsh.

## Chosen output

`assets/audio/sfx/catch.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
