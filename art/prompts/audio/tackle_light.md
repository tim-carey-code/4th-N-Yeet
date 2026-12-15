# SFX: `tackle_light`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/tackle_light.wav` — cue `tackle_light` in
  `data/audio/sfx_catalog.tres`; A LIGHT hit: a tap wrap (Tackle.hit_landed, tier LIGHT).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 655164050

## Prompt

The lightest hit tier: a soft shoulder-pad tap, a low 130-70 Hz body, cloth noise, no anger, 0.3 s. Clearly smaller than the SOLID tackle.

## Chosen output

`assets/audio/sfx/tackle_light.wav` (mono 16-bit 44.1 kHz, peak -6.9 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
