# SFX: `tackle_whiff`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/tackle_whiff.wav` — cue `tackle_whiff` in
  `data/audio/sfx_catalog.tres`; A tackle misses (Tackle.tackle_resolved, BROKEN_TACKLE).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 4012225192

## Prompt

A tackle whiff: pure air, a swish that rises and ends in nothing, 0.3 s, no impact at the end.

## Chosen output

`assets/audio/sfx/tackle_whiff.wav` (mono 16-bit 44.1 kHz, peak -12.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
