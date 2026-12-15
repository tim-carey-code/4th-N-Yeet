# SFX: `tackle`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/tackle.wav` — cue `tackle` in
  `data/audio/sfx_catalog.tres`; A SOLID hit: the middle wrap/hit tier, also a wall pin's down.
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 480259363

## Prompt

A solid street-football tackle: pads meeting with a slap, a 120-58 Hz body drop, two crunch layers and a turf scrape, 0.42 s. Reads as a real shoulder hit, not a drum.

## Chosen output

`assets/audio/sfx/tackle.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
