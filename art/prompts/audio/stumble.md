# SFX: `stumble`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/stumble.wav` — cue `stumble` in
  `data/audio/sfx_catalog.tres`; A tackler stumbles the carrier (Tackle.tackle_resolved, STUMBLE).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2548098230

## Prompt

A stumble: a turf scuff, fabric rustles and a small settle thud, 0.28 s, no big impact.

## Chosen output

`assets/audio/sfx/stumble.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
