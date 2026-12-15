# SFX: `wall_touch`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/wall_touch.wav` — cue `wall_touch` in
  `data/audio/sfx_catalog.tres`; A wall run or wall catch begins (PlayerVisual.anim_event, wall_touch).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3122380834

## Prompt

Hands meeting a steel wall: a soft scuff and one faint metal tick, 0.14 s.

## Chosen output

`assets/audio/sfx/wall_touch.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
