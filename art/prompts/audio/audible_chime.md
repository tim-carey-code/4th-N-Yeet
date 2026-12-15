# SFX: `audible_chime`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/audible_chime.wav` — cue `audible_chime` in
  `data/audio/sfx_catalog.tres`; The player changes the pre-snap call or flips a play (UI bus).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 4128198162

## Prompt

An audible chime on steel: two plates an interval apart (about a fourth), quick ring, 0.28 s. Signals a change, not a confirmation.

## Chosen output

`assets/audio/sfx/audible_chime.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
