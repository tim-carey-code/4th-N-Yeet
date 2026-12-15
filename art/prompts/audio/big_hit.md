# SFX: `big_hit`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/big_hit.wav` — cue `big_hit` in
  `data/audio/sfx_catalog.tres`; A HEAVY hit (Tackle.hit_landed, tier HEAVY).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3008612128

## Prompt

A big hit, tier 3: deeper 105-45 Hz body with soft drive, three pad-crunch layers, a bright pad slap transient and a short room rumble, 0.62 s. Loud and heavy but clean.

## Chosen output

`assets/audio/sfx/big_hit.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
