# SFX: `ui_confirm`

- **Date:** 2026-12-15
- **Tool:** `tools/audio/gen_ui_sfx.py` (deterministic steel-plate partials +
  seeded noise), shipped by the Molten Steel UI work (#794, PR #806) and
  **adopted into #250** — PR #806 merged while #250 was in flight and had
  already replaced this file, so #250 keeps main's version instead of shipping
  a second set of the same cue.
- **Used in:** `assets/audio/sfx/ui_confirm.wav` — cue `ui_confirm` in
  `data/audio/sfx_catalog.tres`; the player presses a menu button or picks a
  play: a heavy slam with a hiss.
- **Licence note:** Original work generated for 4th N Yeet, CC0 (own work). No
  recordings of any game, no reference-game names, and no non-CC0 sources.
- **Seed:** 795 (the cue's own seed in `gen_ui_sfx.py`)

## Prompt

The Molten Steel UI direction (#794, art bible section 6): a heavy slam with
a hiss on confirm — a 420 Hz struck plate carrying the same inharmonic
partial stack (1.0, 2.76, 5.40, 8.93), a 70 Hz thud underneath and the
loudest hiss of the three UI cues (level 0.45, slow 9 1/s decay) so the press
feels weighted, 0.34 s at peak 0.34.

## Chosen output

`assets/audio/sfx/ui_confirm.wav` (mono 16-bit 22050 Hz, 0.34 s, peak -9.4
dBFS, as shipped by #806). Kept: it was already the merged, CEO-reviewed
Molten Steel sound when #250 rebuilt the rest of the set; regenerating it
here would have overwritten merged main for no gain.
