# SFX: `hit_thud`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/hit_thud.wav` — cue `hit_thud` in
  `data/audio/sfx_catalog.tres`; Sub-bass layer under a MONSTER hit (played with big_hit_monster).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3909005255

## Prompt

A pure sub-bass layer: 62 Hz dropping to 30 Hz, slow soft attack, 0.5 s, almost no mid or top. Felt more than heard.

## Chosen output

`assets/audio/sfx/hit_thud.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
