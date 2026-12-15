# SFX: `crowd_gasp`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/crowd_gasp.wav` — cue `crowd_gasp` in
  `data/audio/sfx_catalog.tres`; Interception, forced fumble, big hit, sack (MatchCrowd).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3051098348

## Prompt

A crowd gasp: one sharp rising inhale around 400-1000 Hz, a short held lull, then the murmur lifting again, 0.7 s.

## Chosen output

`assets/audio/sfx/crowd_gasp.wav` (mono 16-bit 44.1 kHz, peak -9.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
