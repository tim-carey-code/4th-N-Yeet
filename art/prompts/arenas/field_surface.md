# Neon Raccoon field surface (issue #445)

- **Date:** 2026-12-11
- **Tool:** Gemini image generation (Tim). Exact prompts: not recorded in the repo yet; Tim to paste them here. Seed not shown.
- **Used in:** `assets/arenas/field/` (`turf_teal.png`, `endzone_tan.png`, `raccoon_logo.png`, `graffiti_0..7.png`), applied by `scripts/match/field_surface.gd` and `scenes/match/field.gd`.
- **Licence note:** Gemini output, Tim's own generations. Checked: the raccoon logo contains no text or real brand. Arena look and logo need CEO sign-off.
- **Status:** in the game, pending CEO sign-off.

## Chosen output
Four Gemini images (2048 px): a teal worn turf, a tan striped end zone, the raccoon logo in a circle and a graffiti splash sheet. Concept reference: `art/concept/Neon Raccoon Boardwalk Arena.png`.

Processing (Python, Pillow): turf and end zone were cross-faded with a half-shifted copy so they tile, then shrunk to 1024 px. The logo got a circular alpha mask just inside its cream rim. The graffiti sheet had its grey background keyed out by saturation, then was split into separate splash decals. Flat unshaded materials, so no lighting cost on the Steam Deck.
