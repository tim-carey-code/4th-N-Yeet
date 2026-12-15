# SFX: `fence_bounce`

- **Date:** 2026-12-15
- **Tool:** Programmatic DSP synthesis (numpy), `tools/audio/gen_real_sfx.py` —
  deterministic, per-cue seed. No AI audio service, no third-party samples.
- **Used in:** `assets/audio/sfx/fence_bounce.wav` — cue `fence_bounce` in
  `data/audio/sfx_catalog.tres`; A player bounces off a chain-link fence (PlayerController.fence_bounced).
- **Licence note:** Original work generated for 4th N Yeet and dedicated CC0
  (own work). No recordings of any game, no reference-game names, and no
  non-CC0 sources were used.
- **Seed:** 1234407134

## Prompt

A body bouncing off chain-link: a low fence thunk, a 28 Hz metallic buzz and about a dozen wire dings rattling out and fading, 0.55 s. Reads as a chain-link fence, not a bell.

## Chosen output

`assets/audio/sfx/fence_bounce.wav` (mono 16-bit 44.1 kHz, peak -10.5 dBFS).
Kept: the first design pass of issue #250 — the layered recipe above is the
chosen output, and rebuilding the script reproduces this exact file.
