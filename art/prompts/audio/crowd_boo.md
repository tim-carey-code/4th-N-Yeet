# SFX: `crowd_boo`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/crowd_boo.wav` — cue `crowd_boo` in
  `data/audio/sfx_catalog.tres`; The human team is intercepted (MatchCrowd).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2377036859

## Prompt

A crowd booing: a low 'ooo' formant sliding down from 430 to 240 Hz, slow and heavy, a dark murmur under it, sparse low voices, 1.4 s.

## Chosen output

`assets/audio/sfx/crowd_boo.wav` (mono 16-bit 44.1 kHz, peak -9.1 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
