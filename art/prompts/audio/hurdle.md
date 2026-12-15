# SFX: `hurdle`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/hurdle.wav` — cue `hurdle` in
  `data/audio/sfx_catalog.tres`; A hurdle starts (PlayerController.hurdled).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 506308934

## Prompt

A hurdle: a rising leap whoosh and a light plant at the top, 0.3 s, airy.

## Chosen output

`assets/audio/sfx/hurdle.wav` (mono 16-bit 44.1 kHz, peak -11.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
