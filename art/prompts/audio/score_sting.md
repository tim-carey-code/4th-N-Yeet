# SFX: `score_sting`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/score_sting.wav` — cue `score_sting` in
  `data/audio/sfx_catalog.tres`; Any score (Events.match_scored).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1257080006

## Prompt

A street-arcade touchdown horn: one A3 saw stab, then an A-major chord (A3, C#4, E4) of detuned band-limited saws with slow vibrato, sub octave underneath, a 5% pitch bend down at the release, 1.25 s. Bright, brassy, celebratory.

## Chosen output

`assets/audio/sfx/score_sting.wav` (mono 16-bit 44.1 kHz, peak -6.0 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
