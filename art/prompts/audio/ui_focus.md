# SFX: `ui_focus`

- **Date:** 2026-12-15
- **Tool:** `tools/audio/gen_ui_sfx.py` (deterministic steel-plate partials +
  seeded noise), shipped by the Molten Steel UI work (#794, PR #806) and
  **adopted into #250** — PR #806 merged while #250 was in flight and had
  already replaced this file, so #250 keeps main's version instead of shipping
  a second set of the same cue.
- **Used in:** `assets/audio/sfx/ui_focus.wav` — cue `ui_focus` in
  `data/audio/sfx_catalog.tres`; focus moves anywhere in the UI (the `UiFx`
  autoload plays it project-wide): a short metal clank.
- **Licence note:** Original work generated for 4th N Yeet, CC0 (own work). No
  recordings of any game, no reference-game names, and no non-CC0 sources.
- **Seed:** 794 (the cue's own seed in `gen_ui_sfx.py`)

## Prompt

The Molten Steel UI direction (#794, art bible section 6): a short metal
clank when focus lands — a struck steel plate at 1180 Hz, the inharmonic
partial stack of a real plate (ratios 1.0, 2.76, 5.40, 8.93 with decays
38-95 1/s) plus a light seeded hiss (level 0.18, decay 120 1/s), 0.09 s at
peak 0.24. Dry, light, and quick so it can fire on every focus move.

## Chosen output

`assets/audio/sfx/ui_focus.wav` (mono 16-bit 22050 Hz, 0.09 s, peak -12.4
dBFS, as shipped by #806). Kept: it was already the merged, CEO-reviewed
Molten Steel sound when #250 rebuilt the rest of the set; regenerating it
here would have overwritten merged main for no gain.
