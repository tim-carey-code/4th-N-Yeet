# SFX: `ui_confirm`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/ui_confirm.wav` — cue `ui_confirm` in
  `data/audio/sfx_catalog.tres`; The player presses a menu button or picks a play (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2643582207

## Prompt

A steel-plate UI confirm: a solid plate clunk at 980 Hz with a low 210-150 Hz body under it, 0.16 s. Metal, decisive.

## Chosen output

`assets/audio/sfx/ui_confirm.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
