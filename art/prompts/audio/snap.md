# SFX: `snap`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/snap.wav` — cue `snap` in
  `data/audio/sfx_catalog.tres`; The ball is snapped (into LIVE from PRE_SNAP).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 912674148

## Prompt

A football snap: leather pop with a hard 5 ms click, a low 150-60 Hz slap under it, a pad puff and one short glove squeak, all inside 0.24 s. Punchy, dry, no tail.

## Chosen output

`assets/audio/sfx/snap.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
