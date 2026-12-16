# SFX: `big_hit_monster`

- **Date:** 2026-12-16
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_hit_layers.py`: deterministic, seeded per cue and variant. No AI audio service and no third-party samples (Stable Audio 3 was not used).
- **Used in:** `assets/audio/sfx/big_hit_monster.wav` (variant B, picked by Tim), cue `big_hit_monster` in `data/audio/sfx_catalog.tres`. Variants B and C and the sound pack's earlier file are in `assets/audio/sfx/hit_candidates/`.
- **Licence note:** Original work generated for 4th N Yeet, dedicated CC0 (own work). No recordings of any game, no third-party sources.

## Prompt

MONSTER hit (the haymaker), three layers: deep thump (86 to 33 Hz) with a 28 Hz sub, four heavy crunch bursts, a low roar-grunt. 1.15 s.

## Chosen output

`assets/audio/sfx/big_hit_monster.wav`, variant B (crunchy, picked by Tim), it replaces Tim's sound pack file, which is kept as `hit_candidates/big_hit_monster_pack.wav`. Measurements are in `art/prompts/audio/hit_layers_report.md`. Not yet listened to.
