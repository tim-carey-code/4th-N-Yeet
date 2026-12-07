# Art bible

**Status:** draft from the Art Director, waiting for CEO sign-off (issue #33).
The look of the game is a creative approval: either CEO can sign off, and nothing here overrides a CEO decision.

This page keeps every model, texture, logo and screen looking like one game, even though most of it starts in AI tools (GPT, Gemini, Meshy). Read it before writing a prompt, and the Art Director reviews every visual asset against it. The rest of the design lives in `docs/gdd/`; this page only covers how things look.

Sources: `docs/gdd/10-teams-logos-uniforms-and-asset-prompts.md` (teams, colors, prompts), `docs/gdd/13-art-animation-and-audio-pipeline.md` (character pipeline), `docs/gdd/14-godot-technical-architecture.md` (performance budget), and the assets already in the repo (listed under "Reference sheet").

## 1. Style pillars

1. **Readable at a glance.** Two teams, 14 players, and a camera pulled back above the field. A player has to read who is who and where the ball is in under a second, including on a Steam Deck's 7" screen at 1280x800. Bold silhouettes and strong team color beat detail.
2. **Street, not stadium.** Games happen in walled lots, yards and rooftops, not NFL stadiums. Worn concrete, murals, chain-link, string lights, floodlights, and crowds on fire escapes and shipping containers.
3. **Stylized, a little heroic.** Characters are stylized semi-realistic: real anatomy, pushed proportions (broad shoulders, big hands, chunky shoes), painted-looking materials, not photoreal skin or cloth. Logos and UI are flat vector with thick dark outlines.
4. **Arcade energy.** Saturated team colors against dark, desaturated environments. Effects (sparks, turf spray, speed lines, the Yeet Meter) may glow; the world does not.
5. **Two teams, two moods.** The Wreckers are heavy, hot and industrial; the Bandits are quick, cool and neon. Every Wreckers asset should feel heavier than its Bandits match.

## 2. Color

**Team palettes** (from GDD 10; use the hex values exactly, never "close enough"):

| | Primary | Secondary | Accent | Dark |
| --- | --- | --- | --- | --- |
| Steel Alley Wreckers | Molten Orange `#E8590C` | Gunmetal `#2B2F33` | Rivet Silver `#A7ADB2` | Soot Black `#111111` |
| Boardwalk Bandits | Riptide Teal `#0FA3B1` | Night Navy `#14213D` | Neon Coral `#FF4F79` | Sand `#F2E2C4` |

**Rules**
- A team's primary color must cover the biggest area of its home uniform, so the two teams read apart from the camera.
- Wreckers orange and Bandits coral are both warm. Never put the two teams' warm colors next to each other as the main read: the main read is orange/gunmetal vs. teal/navy.
- Environments use desaturated base colors (concrete grey, brick, asphalt, worn turf) so the team colors pop. An arena may carry its home team's colors in murals, signs and lights, not on the playing surface lines.
- Field lines are off-white. First-down lines (own 30, opp 30, opp 10) are bold and must stay visible from the gameplay camera (GDD 04).
- Every team color pair used to tell players apart must also differ in brightness, not only hue, for colorblind players (GDD 05 gives receiver icons a shape as well as a color for the same reason).

## 3. Characters

- **One base body, one skeleton.** Every player is built on the shared base body and rig from GDD 13. Rosters are all male (decision 0006). Reference height is **1.83 m**; lean and heavy builds are blend shapes on the same mesh, not new models.
- **Proportions:** athletic and slightly heroic, as in the turnaround reference: broad shoulders, thick forearms, large hands, normal head size (no big-head chibi). Faces are stylized but human; no caricature.
- **Pose for modeling:** A-pose, arms about 45 degrees down, feet shoulder width, as in the turnaround reference. Meshy works from the front view.
- **Helmets:** helmet looks are randomized per player (decision 0005); face masks come from 3 to 4 styles (GDD 10). Team color shows on the shell and stripe.
- **Silhouette test:** a player must still be recognizable as a football player, and his team must be readable, as a flat black silhouette plus a single team-color fill at 64 px tall.
- **Budget:** 20k to 30k triangles per player after cleanup, with LODs (GDD 13 and 14). Body, head, hair and gear are separate meshes on the one skeleton.

## 4. Uniforms

Each team has a home and an away set: jersey, pants, socks and headband, as on the existing uniform sheets.

| | Home | Away |
| --- | --- | --- |
| Wreckers | Gunmetal body, orange riveted shoulder yokes with silver plates, orange side panels, orange numbers. Full-length pants. | Light body, orange and black panels, black numbers. |
| Bandits | Teal and navy with coral stripes, sand numbers. Short pants with navy panels. | Sand body, teal shoulders and stripes, navy numbers. |

- Numbers are made by hand in the team's font (section 6), never by AI.
- Pads and knee pads are part of the uniform model, in the uniform's base color.
- **Differences from GDD 10 that a CEO should settle** (the concept sheets drifted from the written spec):
  - Bandits home: GDD 10 says a *night navy body with a teal and coral wave stripe across the chest*; the concept sheet has a *teal body with navy sleeves and coral stripes*, and no wave.
  - Bandits away: GDD 10 says *coral numbers*; the sheet has *navy numbers*.
  - Wreckers away: GDD 10 says a *white body*; the sheet is *light grey*.
  Until a CEO picks, the written GDD 10 spec is the source of truth and the sheets are mood references.

## 5. Arenas

- **Layout first, art second.** Field size, wall height and wall types come from the arena data (`docs/gdd/04-field-walls-and-physics.md`): 80 x 40 yd plus 10 yd end zones, walls 3 m tall, all around. Concept art sets the mood; it does not change the field.
- **Wall surfaces must read as their type**, because they change gameplay: concrete or brick (wall moves allowed), padded billboards (wall moves allowed, fictional sponsors only), chain-link (no wall runs; players bounce off). A player must be able to tell from the camera which walls he can run on.
- **Lighting:** dusk or night, warm floodlights and string lights, one shadowed light for Steam Deck (GDD 14). Baked lighting where possible.
- **Crowd:** low-poly or billboard spectators above the walls (fire escapes, containers, rooftops), never on the field.
- **Home arenas** (GDD 10): Wreckers in a rust-belt steel mill yard (brick, rail cars, sparks); Bandits on a seaside boardwalk at night (neon arcade signs, Ferris wheel). The Bandits concept is a rooftop lot above the boardwalk; that fits, as long as the Ferris wheel, neon and sea stay in view.

## 6. Logos and type

- **Flat vector, thick dark outlines, limited palette, strong silhouette at 64 px** (GDD 10). Both primary logos already in the repo meet this.
- **AI never makes letters.** Logos are generated without text. Wordmarks and jersey numbers are set by hand in open-license fonts: Wreckers in Anton or Bebas Neue, Bandits in Bungee.
- The winning logo is cleaned up in a vector tool (Inkscape trace plus manual fixes) and recolored to the exact palette hex values before it ships.
- Team names and logos need a trademark search before they go on a store page (GDD 10 and 18).

## 7. Never

- No NFL, EA or real team names, logos, playbook names, stadiums or player likenesses, and no prompts that name them (`AGENTS.md`).
- No real brand names on billboards: fictional sponsors only.
- No raw Mixamo FBX or other raw downloads in the repo; only the exported `.glb` (`AGENTS.md`).
- No AI-generated text in shipped art.
- No asset ships without its prompt and chosen output logged in `art/prompts/` (Steam AI disclosure).

## 8. Reference sheet

What is already in the repo and what it gets right:

| File | Use it for | Notes |
| --- | --- | --- |
| `art/concept/Athletic Character Turnaround Reference.png` | Base body proportions, A-pose, front and side views | The proportions and level of realism to aim for. Plain workout clothes, so Meshy gets a clean body. |
| `art/concept/Steel Alley Wreckers Uniform Sheet-1.png` | Wreckers home and away uniforms | Riveted silver shoulder plates and molten-orange panels nail the team; away body is grey, not white (see section 4). |
| `art/concept/Boardwalk Bandits Uniform Collection-2.png` | Bandits home and away uniforms | Good contrast with the Wreckers; drifts from GDD 10 (see section 4). |
| `art/concept/Neon Raccoon Boardwalk Arena.png` | Arena mood: walls, murals, lights, crowd placement | Shows concrete walls with team murals, chain-link sections and the crowd above the walls. Field proportions in the image are not to scale. |
| `assets/ui/logos/Molten Wrecking Ball Shield.png` | Wreckers primary logo | Flat vector, thick outlines, reads at small sizes. |
| `assets/ui/logos/Riveted Molten Steel W Logo.png` | Wreckers secondary mark | |
| `assets/ui/logos/Boardwalk Bandit Raccoon Emblem.png` | Bandits primary logo | Flat vector, thick outlines; the Ferris wheel ties it to the arena. |
| `assets/ui/logos/Mischievous Raccoon Football Emblem.png` | Bandits secondary mark | |

The prompts behind these are logged in `art/prompts/2026-12-07-team-concept-art.md`. The prompt library is `art/prompts/README.md`.

## 9. Review checklist (Art Director)

For every visual asset or PR, check:

- [ ] Matches the style pillars (section 1): readable, street, stylized, arcade.
- [ ] Uses the exact team hex values; the two teams still read apart, in color and in brightness.
- [ ] Characters: built on the shared base body and skeleton, 1.83 m reference, 20k to 30k triangles with LODs.
- [ ] Arenas: field and walls match the arena data; wall types read correctly from the camera.
- [ ] No AI-made text; wordmarks and numbers use the team fonts.
- [ ] Nothing from the "Never" list (section 7).
- [ ] Prompt, tool, date and chosen output logged in `art/prompts/` (`log-asset-prompt` skill).
- [ ] Binaries are Git LFS pointers; no `.fbx`.
- [ ] Logos, team names, uniforms and arena looks: a CEO has signed off.
