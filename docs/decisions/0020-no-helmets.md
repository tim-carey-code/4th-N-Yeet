# 0020: No helmets

**Status:** proposed (Dec 2026). Issue #783, part of Haymaker (#782). Tim decided this on 2026-12-15; Nick to confirm. Supersedes `0005-helmets-randomized.md`.

**Decision:** No player wears a helmet or a face mask. Every player is bare headed. Heads, hair and soft headwear (headbands, durags, beanies) carry a player's look, and the team logo sits on the jersey. This holds for 7v7 and 11v11.

**Why:** It fits a street game better than a stadium look, shows off faces and hair, and removes work: no helmet mesh, no helmet-on version of every head and hairstyle, and no face mask styles.

**Consequences:**
- `art/bible.md` section 3, `docs/gdd/08-players-customization-and-ratings.md` and `docs/gdd/18-things-we-might-have-overlooked-risks-and-legal.md` say no helmets.
- `PlayerData.wears_helmet`, the Franchise prospect helmet chance and the helmet gear slot are no longer used. They are removed, or ignored for old saves, when the new base body lands (#793). Until then the game is unchanged.
- Helmet styles and face masks leave the cosmetics list in `docs/gdd/16-business-model-free-to-play-cosmetics-only.md` when that page is next edited; headwear takes their place.
- The Wreckers splash prompt in `art/prompts/splash/` shows a helmet. It is a logged record of a past prompt and stays as it is; new prompts say "no helmet".
