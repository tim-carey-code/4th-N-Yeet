# SFX: `turbo`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/turbo.wav` — cue `turbo` in
  `data/audio/sfx_catalog.tres`; Turbo starts on a runner (new in #250, MatchSfx polls the body).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1260419220

## Prompt

Turbo spooling up: a whoosh whose band climbs from 260 Hz to 2.5 kHz with a faint low takeoff under it and a subtle rising tone inside the noise, 0.55 s. Motion, not a jet.

## Chosen output

`assets/audio/sfx/turbo.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
