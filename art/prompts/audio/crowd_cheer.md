# SFX: `crowd_cheer`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/crowd_cheer.wav` — cue `crowd_cheer` in
  `data/audio/sfx_catalog.tres`; Touchdown, wall catch, first down (MatchCrowd).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1073485034

## Prompt

A crowd roaring for a touchdown: fast bright swell, a second brighter layer coming in, a volley of claps for the first 0.7 s and many excited voice chirps, 1.6 s, then settling.

## Chosen output

`assets/audio/sfx/crowd_cheer.wav` (mono 16-bit 44.1 kHz, peak -9.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
