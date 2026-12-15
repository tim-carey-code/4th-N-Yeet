# SFX: `play_clock_tick`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/play_clock_tick.wav` — cue `play_clock_tick` in
  `data/audio/sfx_catalog.tres`; The play clock reaches each displayed second from 5 to 1 (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 720162582

## Prompt

A play-clock tick: a dry high steel tick, all attack and no tail, 0.06 s.

## Chosen output

`assets/audio/sfx/play_clock_tick.wav` (mono 16-bit 44.1 kHz, peak -14.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
