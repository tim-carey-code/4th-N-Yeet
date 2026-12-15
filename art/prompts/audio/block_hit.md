# SFX: `block_hit`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/block_hit.wav` — cue `block_hit` in
  `data/audio/sfx_catalog.tres`; A blocker engages a rusher (Blocking.contact_made, cooldown).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 945536897

## Prompt

A line block: one soft pad pop, mid 180-90 Hz body and a pad puff, 0.16 s. Deliberately small; it fires at every snap.

## Chosen output

`assets/audio/sfx/block_hit.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
