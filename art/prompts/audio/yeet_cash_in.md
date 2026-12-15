# SFX: `yeet_cash_in`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/yeet_cash_in.wav` — cue `yeet_cash_in` in
  `data/audio/sfx_catalog.tres`; Events.yeet_meter_activated fires (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3052638533

## Prompt

The Yeet Meter cash-in: a sub drop under a cascade of three steel plates rising in pitch and a shimmer that sweeps up to 5 kHz, 0.6 s. Big, arcade, cash-register-meets-metal.

## Chosen output

`assets/audio/sfx/yeet_cash_in.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
