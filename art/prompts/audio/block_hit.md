# SFX: `block_hit`

- **Date:** 2026-12-16
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_hit_layers.py`: deterministic, seeded per cue and variant. No AI audio service and no third-party samples (Stable Audio 3 was not used).
- **Used in:** `assets/audio/sfx/block_hit.wav` (variant B, picked by Tim), cue `block_hit` in `data/audio/sfx_catalog.tres`. Variants B and C and the sound pack's earlier file are in `assets/audio/sfx/hit_candidates/`.
- **Licence note:** Original work generated for 4th N Yeet, dedicated CC0 (own work). No recordings of any game, no third-party sources.

## Prompt

A blocker's pad pop, three layers but quiet: short thump (190 to 120 Hz), one soft crunch, a trace of air. 0.28 s.

## Chosen output

`assets/audio/sfx/block_hit.wav`, variant B (crunchy, picked by Tim), it replaces Tim's sound pack file, which is kept as `hit_candidates/block_hit_pack.wav`. Measurements are in `art/prompts/audio/hit_layers_report.md`. Not yet listened to.
