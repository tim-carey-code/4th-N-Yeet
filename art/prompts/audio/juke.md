# SFX: `juke`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/juke.wav` — cue `juke` in
  `data/audio/sfx_catalog.tres`; A juke starts (PlayerController.juked).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2620790145

## Prompt

A juke: one plant scuff and a short sideways swish, 0.2 s, light and quick.

## Chosen output

`assets/audio/sfx/juke.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
