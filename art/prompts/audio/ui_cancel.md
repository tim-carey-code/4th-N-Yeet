# SFX: `ui_cancel`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/ui_cancel.wav` — cue `ui_cancel` in
  `data/audio/sfx_catalog.tres`; The player backs out of a menu or the audible strip (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2714928337

## Prompt

A steel-plate UI cancel: a plate that flexes downward in pitch and a muted second hit a moment later, 0.15 s.

## Chosen output

`assets/audio/sfx/ui_cancel.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
