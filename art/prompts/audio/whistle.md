# SFX: `whistle`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/whistle.wav` — cue `whistle` in
  `data/audio/sfx_catalog.tres`; The play is dead (Events.match_phase_changed into WHISTLE).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 449218472

## Prompt

A referee's pea whistle blown hard on an outdoor street lot: a bright 2.1-2.2 kHz trill with the pea rattling around 27 Hz so the tone chops in and out, breathy noise around it, a tiny metal body ping at the very start, about 0.75 s, firm attack, clean cut at the end. No music, no voice.

## Chosen output

`assets/audio/sfx/whistle.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
