# SFX: `move_beat`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/move_beat.wav` — cue `move_beat` in
  `data/audio/sfx_catalog.tres`; A carrier move beats a tackle (Tackle.move_beat_tackle).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 3683871442

## Prompt

A move-beat: a rising swish with a snappy high cut tick two-thirds through, 0.3 s. Reads as 'he won that exchange'.

## Chosen output

`assets/audio/sfx/move_beat.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
