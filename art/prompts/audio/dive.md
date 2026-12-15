# SFX: `dive`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/dive.wav` — cue `dive` in
  `data/audio/sfx_catalog.tres`; A dive starts (PlayerController.dove).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2528728250

## Prompt

A dive: body hits turf, then a long slide with crumbling grit ticks as he goes, band sliding down from 700 to 300 Hz, 0.55 s.

## Chosen output

`assets/audio/sfx/dive.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
