# SFX: `wall_jump`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/wall_jump.wav` — cue `wall_jump` in
  `data/audio/sfx_catalog.tres`; A wall jump kicks off (PlayerController.wall_jumped).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1629233869

## Prompt

A wall jump: a foot kick, a scuff on the steel and a springy rising swish off the wall, 0.3 s.

## Chosen output

`assets/audio/sfx/wall_jump.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
