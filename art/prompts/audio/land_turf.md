# SFX: `land_turf`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/land_turf.wav` — cue `land_turf` in
  `data/audio/sfx_catalog.tres`; A runner touches down (PlayerVisual.anim_event, land).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3171808838

## Prompt

A runner landing: two quick turf impacts 65 ms apart, body and scuff, 0.22 s.

## Chosen output

`assets/audio/sfx/land_turf.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
