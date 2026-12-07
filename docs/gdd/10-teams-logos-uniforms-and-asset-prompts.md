# Teams, logos, uniforms and asset prompts

The two launch teams are built as opposites: the **Steel Alley Wreckers** (heavy, run-first, big hitters) and the **Boardwalk Bandits** (fast, tricky, lateral-happy). Contrast makes the matchup readable from colors alone and teaches players two styles.

|  | Steel Alley Wreckers | Boardwalk Bandits |
| --- | --- | --- |
| Home turf | Rust-belt steel mill yard: brick walls, rail cars, sparks | Seaside boardwalk at night: neon arcade signs, Ferris wheel |
| Identity | Power runs, play-action, big hits | Speed, trick plays, laterals, wall throws |
| Roster shape | Heavier players, high Strength and Hit Power | Lighter players, high Speed, Agility and Style |
| Colors | Molten Orange #E8590C, Gunmetal #2B2F33, Rivet Silver #A7ADB2, Soot Black #111111 | Riptide Teal #0FA3B1, Neon Coral #FF4F79, Sand #F2E2C4, Night Navy #14213D |
| Primary logo | Spiked wrecking ball on a chain with molten cracks, in a shield | Grinning raccoon in a bandit mask clutching a football, Ferris wheel behind |
| Secondary mark | "W" made of riveted steel I-beams | Raccoon burglar with crossed footballs |
| Wordmark font (by hand, not AI) | Anton or Bebas Neue (open-license fonts) | Bungee (open-license font) |
| Home jersey | Gunmetal body, orange riveted shoulder yokes, silver trim | Night navy body, teal and coral wave stripe across the chest |
| Away jersey | White body, orange and gunmetal sleeve stripes | Sand body, teal sleeves, coral numbers |
| Announcer tag | "The Wreckers come to work." | "Bandits strike again!" |

Check both names with a trademark search before they go on a store page (see legal notes).

**How to use these prompts**

- Run each prompt in both GPT image generation and Gemini; make 8 to 20 candidates; CEOs pick one.
- AI is bad at text, so logos are generated **without letters**. Wordmarks and numbers are made by hand with a licensed font.
- Clean the winner in a vector tool (Inkscape trace + manual fixes) so it scales to any size and gets exact brand colors.
- Keep every prompt, seed and chosen output in `/art/prompts/` with the date and tool, for the Steam AI disclosure and for consistency.

**Wreckers: primary logo**

```text
Sports team logo for a fictional street football team, the Steel Alley Wreckers. A heavy spiked wrecking ball swinging on a thick chain, glowing molten-orange cracks across the ball, a few sparks flying off one side, set inside an angular shield badge. Bold flat vector style, thick black outlines, clean geometric shapes, strong silhouette that reads at 64 pixels. Limited palette: molten orange #E8590C, gunmetal gray #2B2F33, rivet silver #A7ADB2, black #111111. Centered, front-facing, no text, no letters, no gradients, no photorealism, plain white background. Original design, not based on any real team's logo.
```

**Wreckers: secondary mark**

```text
Monogram badge for a fictional sports team: a single bold capital W built from riveted steel I-beams, slight 3/4 bevel, molten orange #E8590C edges glowing on gunmetal #2B2F33 steel, rivet silver #A7ADB2 highlights. Flat vector sports-logo style, thick outlines, centered, plain white background, no other text.
```

**Bandits: primary logo**

```text
Sports team logo for a fictional street football team, the Boardwalk Bandits. A mischievous grinning raccoon wearing a classic bandit eye mask, clutching a football under one arm, leaning forward like it is about to run, with a partial Ferris wheel silhouette behind it inside a circular badge. Bold flat vector style, thick outlines, clean shapes, strong silhouette that reads at 64 pixels. Limited palette: riptide teal #0FA3B1, neon coral #FF4F79, sand #F2E2C4, night navy #14213D. Centered, front-facing, no text, no letters, no gradients, plain white background. Original design, not based on any real team's logo.
```

**Bandits: secondary mark**

```text
Secondary sports logo: just a raccoon's masked face, front view, sly grin, with two footballs crossed behind it like an X. Flat vector style, thick outlines, palette riptide teal #0FA3B1, neon coral #FF4F79, sand #F2E2C4, night navy #14213D. Centered, plain white background, no text.
```

**Uniform concept sheet** (swap team name, colors and description per team)

```text
Uniform design sheet for a fictional 7-on-7 street football team, the [TEAM NAME]. Show front and back views of a home jersey and an away jersey side by side as flat-lay orthographic illustrations on a plain light gray background. Home: [HOME DESCRIPTION]. Away: [AWAY DESCRIPTION]. Short-sleeve athletic jersey cut, matching pants, socks and headband. Large plain block numbers front and back. Clean vector illustration, even lighting, no real brands, no logos from real teams, no extra text.
```

The concept sheet is a reference only. In game, one jersey model is shared by every team; the Technical Artist paints color masks (base, trim, stripe, panel) on its UV layout, and a shader fills them with team colors. Names and numbers come from a number atlas texture, so any jersey number from 0 to 99 works without new art.

**Home arena concept art** (one per team)

```text
Concept art, wide high-angle establishing shot of a walled street football field inside [SETTING]. Painted turf field with bold yard lines, 10-foot walls of [WALL MATERIALS] all around, a small crowd watching from rooftops, stacked containers and fire escapes, [LIGHTING]. Stylized realism like a modern arcade sports game, saturated colors, readable layout from above, no players, no text, no real brands.
```

Wreckers: SETTING = an abandoned steel mill yard; WALL MATERIALS = brick, riveted steel plates and one chain-link fence section; LIGHTING = orange dusk with sparks from a furnace. Bandits: SETTING = a seaside boardwalk; WALL MATERIALS = padded neon billboards and chain-link toward the beach; LIGHTING = night, neon teal and coral signs, Ferris wheel lights.

**Base player character** (image first, then Meshy image-to-3D)

```text
Full-body character reference sheet of an athletic male street football player, front view and side view, A-pose with arms at 45 degrees, neutral expression, short hair, plain gray fitted tank top, plain athletic pants and sneakers, no helmet, no logos, no accessories. Stylized-realistic proportions like a modern arcade sports game. Even studio lighting, no shadows, plain white background, entire body visible from head to feet.
```

In Meshy: image-to-3D from the front view, A-pose if offered, a mid-range polycount (aim for 20k to 30k triangles after cleanup). Rosters are all male, so this one base body covers every player. Heads are generated as separate busts with the same lighting and pose prompt, then joined at the neck in Blender, with the jersey collar hiding the seam.

**Prompt template for the 6 extra league teams:** reuse the logo and uniform prompts with a new name, mascot, setting and 4-color palette. Starting ideas to check: Rail Yard Rattlers, Rooftop Owls, Overpass Outlaws, Blacktop Bison, Uptown Meteors, Junction Jackals.

**Other assets to prompt for:** football and a helmet with 3 to 4 face mask styles (Meshy), cones, barrels, crates, fences, billboards with fictional sponsors, low-poly crowd members, UI icons, loading-screen art, team-select splash art, Steam capsule art (finish capsules by hand so text is crisp).
