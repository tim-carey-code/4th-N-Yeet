# SFX: `wall_hit`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/wall_hit.wav` — cue `wall_hit` in
  `data/audio/sfx_catalog.tres`; Carrier pinned against a wall (Tackle.wall_pinned).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 4219331969

## Prompt

A body slammed into a steel wall: a 310 Hz struck-plate clang with inharmonic ring, a 110-50 Hz body thud, a scrape sliding down the metal and a hard click, 0.62 s.

## Chosen output

`assets/audio/sfx/wall_hit.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
