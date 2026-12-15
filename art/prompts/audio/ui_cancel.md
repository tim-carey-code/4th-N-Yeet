# SFX: `ui_cancel`

- **Date:** 2026-12-15
- **Tool:** `tools/audio/gen_ui_sfx.py` (deterministic steel-plate partials +
  seeded noise), shipped by the Molten Steel UI work (#794, PR #806) and
  **adopted into #250** — PR #806 merged while #250 was in flight and had
  already replaced this file, so #250 keeps main's version instead of shipping
  a second set of the same cue.
- **Used in:** `assets/audio/sfx/ui_cancel.wav` — cue `ui_cancel` in
  `data/audio/sfx_catalog.tres`; the player backs out of a menu or the audible
  strip: a low clunk.
- **Licence note:** Original work generated for 4th N Yeet, CC0 (own work). No
  recordings of any game, no reference-game names, and no non-CC0 sources.
- **Seed:** 796 (the cue's own seed in `gen_ui_sfx.py`)

## Prompt

The Molten Steel UI direction (#794, art bible section 6): a low clunk on
cancel — a 260 Hz struck plate with the shared inharmonic partial stack
(1.0, 2.76, 5.40, 8.93), a 55 Hz thud under it and only a little hiss
(level 0.12, 30 1/s decay), 0.2 s at peak 0.28. Lower and blunter than the
focus clank, so backing out reads as heavier, not brighter.

## Chosen output

`assets/audio/sfx/ui_cancel.wav` (mono 16-bit 22050 Hz, 0.2 s, peak -11.1
dBFS, as shipped by #806). Kept: it was already the merged, CEO-reviewed
Molten Steel sound when #250 rebuilt the rest of the set; regenerating it
here would have overwritten merged main for no gain.
