# SFX: `big_hit_monster`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/big_hit_monster.wav` — cue `big_hit_monster` in
  `data/audio/sfx_catalog.tres`; A MONSTER hit (Tackle.hit_landed, tier MONSTER).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 2098461827

## Prompt

The monster haymaker: an 85-32 Hz sub drop under four crunch layers and a slap, bodies settling at the end, 0.92 s. The biggest sound in the game; the catalog plays hit_thud with it.

## Chosen output

`assets/audio/sfx/big_hit_monster.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
