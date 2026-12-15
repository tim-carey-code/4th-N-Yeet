# SFX: `ui_focus`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/ui_focus.wav` — cue `ui_focus` in
  `data/audio/sfx_catalog.tres`; Focus enters a menu or play-picker button (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3330547335

## Prompt

A steel-plate UI focus tick: a small high plate at 2.1 kHz with inharmonic partials and an onset tick, 0.09 s, light and dry.

## Chosen output

`assets/audio/sfx/ui_focus.wav` (mono 16-bit 44.1 kHz, peak -14.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
