# Loading splash screen: Boardwalk Bandits vs. Steel Alley Wreckers

- **Date:** 2026-12-07
- **Tool:** Gemini image generation (via Antigravity `image-generator`)
- **Used in:** Concept candidates under `art/concept/` (issue #70); CEO-approved winner will move to `assets/ui/` for the loading/boot splash screen.
- **Licence note:** Review current Gemini commercial image-generation terms before shipping (GDD 18); disclose as player-facing AI-generated art in the Steam AI content disclosure.

## Reference images supplied
- `art/concept/Boardwalk Bandits Uniform Collection-2.png`
- `art/concept/Steel Alley Wreckers Uniform Sheet-1.png`
- `art/concept/Neon Raccoon Boardwalk Arena.png`
- `assets/ui/logos/Boardwalk Bandit Raccoon Emblem.png`
- `assets/ui/logos/Molten Wrecking Ball Shield.png`

## Candidate 1 — Clean text-free background (art bible compliant)

### Prompt
```text
Generate a widescreen 16:9 (1920x1080 or high-res 16:9) video game loading splash screen background artwork for a fictional 3D arcade street football game called 4th N Yeet: "Boardwalk Bandits vs. Steel Alley Wreckers".

Dynamic split-world face-off inside a walled urban street football arena at dusk/night, framed for 16:9 and 16:10 (Steam Deck) loading screens.
LEFT SIDE (Boardwalk Bandits): A fast, athletic male street football ball carrier wearing the Bandits home jersey (riptide teal #0FA3B1, neon coral #FF4F79 stripes, night navy #14213D pants, teal/coral headband, no helmet, plain unbranded cleats), mid-air sprinting/kicking off a 10-foot concrete arena wall with a football tucked under his arm, agile and stylish. Behind him: seaside boardwalk at night, glowing neon teal and coral arcade lights, a lit Ferris wheel silhouette, and rooftop/shipping-container spectators.
RIGHT SIDE (Steel Alley Wreckers): A heavy, powerful male street football defender wearing the Wreckers home jersey (gunmetal #2B2F33, molten orange #E8590C accents, riveted silver #A7ADB2 shoulder yokes, wearing a dark gunmetal football helmet with facemask), charging low and hard toward the center for a bone-rattling tackle. Behind him: rust-belt steel mill yard at orange dusk, weathered brick walls, glowing molten sparks flying from a furnace, floodlights, and chain-link fences.
CENTER: Dramatic clash of cool neon teal/coral speed streaks on the left meeting blazing molten-orange sparks and turf spray on the right, with a darker twilight sky in the upper-center third to leave clean breathing room for an in-game title overlay later.
STYLE: Stylized realism like a modern arcade sports game, heroic athletic proportions, bold silhouettes, painted-textured materials, saturated team colors popping against gritty dark urban environments, cinematic stadium floodlights and rim lighting.
STRICT RULES: NO TEXT, NO LETTERS, NO NUMBERS ON JERSEYS OR SIGNS, NO REAL BRANDS, NO NFL OR EA LOGOS. Pure text-free key art background.
```

### Output
- `art/concept/splash_bandits_vs_wreckers_clean.png` (1376x768) — Text-free background following `art/bible.md` section 6 ("AI never makes letters"), leaving dark twilight sky room up top for hand-set Godot title typography and localized loading text.

## Candidate 2 — Full titled mockup ("4TH N YEET" + team emblems + VS)

### Prompt
```text
Generate a widescreen 16:9 video game splash screen mockup poster for a fictional 3D arcade street football game titled "4TH N YEET" featuring a "Boardwalk Bandits VS Steel Alley Wreckers" rivalry showcase.

High-energy arcade street football cover / loading splash screen.
LEFT HALF: Boardwalk Bandits (riptide teal #0FA3B1, neon coral #FF4F79, night navy #14213D, sand #F2E2C4) — agile street football player leaping off a graffiti wall to make a wild one-handed wall catch, glowing seaside Ferris wheel and boardwalk lights behind him, with the circular grinning masked raccoon emblem subtly glowing in the upper-left background.
RIGHT HALF: Steel Alley Wreckers (molten orange #E8590C, gunmetal #2B2F33, rivet silver #A7ADB2, soot black #111111) — bruising defender in riveted steel-shoulder uniform and dark helmet exploding forward through flying molten sparks and brick mill yard floodlights, with the spiked molten wrecking ball shield emblem subtly glowing in the upper-right background.
TOP CENTER: Bold, gritty urban-arcade metallic/neon title lockup reading "4TH N YEET" (clean, crisp, high-impact arcade lettering — no misspelled words, no extra gibberish text), and a small electric "VS" spark between the two sides.
STYLE: Stylized realism like a modern arcade sports game, saturated team colors against dark gritty walled street arenas, dramatic floodlight rim lighting, flying sparks and turf dust.
STRICT RULES: Original fictional teams only, NO real brands, NO NFL or EA marks.
```

### Output
- `art/concept/splash_bandits_vs_wreckers_titled_mockup.png` (1376x768) — Concept mockup showing the full titled splash composition with both team emblems and "VS" lockup. Per `art/bible.md` section 6, if this direction is picked, shipped typography should be set by hand in Godot/vector over clean art.

## Chosen output
Pending CEO creative sign-off on issue #70.
