# SFX: `footstep_turf`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/footstep_turf.wav` — cue `footstep_turf` in
  `data/audio/sfx_catalog.tres`; A foot plants (PlayerVisual.anim_event, cooldown over all runners).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1095545620

## Prompt

One cleat plant on turf: a very short scuff, a hint of turf rip, 0.12 s, quiet enough to layer fourteen runners.

## Chosen output

`assets/audio/sfx/footstep_turf.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
