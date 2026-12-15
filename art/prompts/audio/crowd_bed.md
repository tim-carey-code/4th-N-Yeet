# SFX: `crowd_bed`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/crowd_bed.wav` — cue `crowd_bed` in
  `data/audio/sfx_catalog.tres`; Loops from the first play call to the end (Crowd bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3767764281

## Prompt

A seamless outdoor street-lot crowd bed, 5 s loop: murmur with formants around 500-900 Hz, slow undulation, stadium air on top, sparse individual voices and two distant shouts. No music, no applause pattern, must loop with no seam.

## Chosen output

`assets/audio/sfx/crowd_bed.wav` (mono 16-bit 44.1 kHz, peak -9.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
