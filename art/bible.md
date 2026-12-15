# Art bible

**Status:** draft from the Art Director, waiting for CEO sign-off (issue #33).
The look of the game is a creative approval: either CEO can sign off, and nothing here overrides a CEO decision.

This page keeps every model, texture, logo and screen looking like one game, even though most of it starts in AI tools (GPT, Gemini, Meshy). Read it before writing a prompt, and the Art Director reviews every visual asset against it. The rest of the design lives in `docs/gdd/`; this page only covers how things look.

Sources: `docs/gdd/10-teams-logos-uniforms-and-asset-prompts.md` (teams, colors, prompts), `docs/gdd/13-art-animation-and-audio-pipeline.md` (character pipeline), `docs/gdd/14-godot-technical-architecture.md` (performance budget), and the assets already in the repo (listed under "Reference sheet").

## 1. Style pillars

1. **Readable at a glance.** Two teams (7v7 now, 11v11 later), seen from a low chase camera on runs and a wider one on passes (Haymaker, issue #784). A player has to read who is who and where the ball is in under a second, including on a Steam Deck's 7" screen at 1280x800. Bold silhouettes and strong team color beat detail.
2. **Street, not stadium.** Games happen in walled lots, yards and rooftops, not NFL stadiums. Worn concrete, murals, chain-link, string lights, floodlights, and crowds on fire escapes and shipping containers.
3. **Big, bulky and exaggerated.** Characters are stylized, not semi-realistic: every player looks like he could run through a wall. Proportions are pushed hard (section 3), with painted-looking materials, not photoreal skin or cloth. (Tim, 2026-12-15; this replaces "a little heroic".) Logos are flat vector with thick dark outlines; menus and HUD follow the Molten Steel UI look (section 6).
4. **Arcade energy.** Saturated team colors against dark, desaturated environments. Effects (sparks, turf spray, speed lines, the Yeet Meter) may glow; the world does not.
5. **Two teams, two moods.** The Wreckers are heavy, hot and industrial; the Bandits are quick, cool and neon. Every Wreckers asset should feel heavier than its Bandits match.

## 2. Color

**Team palettes** (from GDD 10; use the hex values exactly, never "close enough"):

| | Primary | Secondary | Accent | Dark |
| --- | --- | --- | --- | --- |
| Steel Alley Wreckers | Molten Orange `#E8590C` | Gunmetal `#2B2F33` | Rivet Silver `#A7ADB2` | Soot Black `#111111` |
| Boardwalk Bandits | Riptide Teal `#0FA3B1` | Night Navy `#14213D` | Neon Coral `#FF4F79` | Sand `#F2E2C4` |

**Rules**
- **The teams are told apart by brightness first, hue second.** Both home bodies in GDD 10 are near-black (Gunmetal and Night Navy), and Molten Orange vs. Riptide Teal differ in hue but hardly in brightness (relative luminance about 0.24 vs. 0.30). So hue alone fails for colorblind players and at a distance.
- **Matchup rule (approved by Tim, 2026-12-08; enforced in match setup, issue #153):** in every game the home team wears its dark home set and the visitors wear their light away set (Wreckers white, Bandits sand). One team is always dark and one always light. If the same team is on both sides, the visitor wears the other team's light set (or a neutral light alternate).
- Team accent colors (orange, teal, coral, silver) are trim and panels; they help, but they never carry the team read on their own.
- Environments use desaturated base colors (concrete grey, brick, asphalt, worn turf) so the team colors pop. An arena may carry its home team's colors in murals, signs and lights, not on the playing surface lines.
- Field lines are off-white. First-down lines (own 30, opp 30, opp 10) are bold and must stay visible from the gameplay camera (GDD 04).
- Every team color pair used to tell players apart must also differ in brightness, not only hue, for colorblind players (GDD 05 gives receiver icons a shape as well as a color for the same reason).

## 3. Characters

- **One base body, one skeleton.** Every player is built on the shared base body and rig from GDD 13. Rosters are all male for 1.0 (decision 0006, to be revisited before 1.0). Reference height is **1.83 m**; lean and heavy builds are blend shapes on the same mesh, not new models.
- **Proportions:** big, bulky and exaggerated (Tim, 2026-12-15, Haymaker issue #782). Targets, to be confirmed by the body spike (#787):
  - Shoulders and chest much wider and deeper than a real athlete's; the torso is a wedge from shoulders to waist.
  - Thick neck and traps, oversized upper arms and forearms, large hands.
  - Heavy thighs and calves and chunky shoes, so the player looks planted.
  - Normal head size, which reads small on the wide frame (no big-head chibi). Faces are stylized but human; no caricature.
  - Builds read apart by silhouette: linemen are the widest and heaviest, skill players are still muscular but narrower at the waist.
  - Joint positions stay where the shared skeleton has them, so every clip still fits: bulk comes from the mesh, not from longer bones.
- **Pose for modeling:** A-pose, arms about 45 degrees down, feet shoulder width, as in the turnaround reference. Meshy works from the front view.
- **No helmets** (decision 0020, which supersedes 0005). Every player is bare headed, so heads, hair and headwear (headbands, durags, beanies) carry the personality. No helmet-on versions and no face masks are needed. The team logo sits on the jersey.
- **Silhouette test:** a player must still be recognizable as a football player, and his team must be readable, as a flat black silhouette plus a single team-color fill at 64 px tall.
- **Budget:** 20k to 30k triangles per player after cleanup, with LODs (GDD 13 and 14). Body, head, hair and gear are separate meshes on the one skeleton.

## 4. Uniforms

**One jersey model for every team** (GDD 10, GDD 08). The Technical Artist paints color masks on its UV layout (base, trim, stripe, panel), and a shader fills them with team colors. Numbers come from a 0 to 99 number atlas, drawn live by the shader. So:
- **Every uniform design must map onto those mask regions.** A detail that isn't a mask region (for example the Wreckers' riveted silver shoulder plates, or a Bandits wave stripe) needs either its own mask region or a decal, agreed with the Technical Artist before the design is final.
- Concept sheets are mood references for color and pattern; they are not the model.

**The spec (GDD 10, the source of truth):**

| | Home | Away |
| --- | --- | --- |
| Wreckers | Gunmetal body, orange riveted shoulder yokes, silver trim | White body, orange and gunmetal sleeve stripes |
| Bandits | Night navy body, teal and coral wave stripe across the chest | Sand body, teal sleeves, coral numbers |

**Where the concept sheets drifted from the spec** (compared side by side; a CEO decides whether to keep the spec or adopt the sheets):

| Set | GDD 10 says | The sheet shows |
| --- | --- | --- |
| Wreckers home | Silver trim | Orange trim; silver only on the shoulder and hip plates |
| Wreckers away | White body; orange and gunmetal sleeve stripes | Light grey body; black cuffs, orange shoulder panels, no sleeve stripes; black instead of gunmetal, including the numbers |
| Bandits home | Night navy body; teal and coral wave stripe across the chest | Teal body, navy sleeves, coral stripes; no wave; navy pants with coral and teal panels |
| Bandits away | Teal sleeves; coral numbers | Sand sleeves with teal and navy stripes; navy numbers; no coral anywhere |

Until a CEO picks, build to the GDD 10 spec.

## 5. Arenas

- **Layout first, art second.** Field size, wall height and wall types come from the arena data (`docs/gdd/04-field-walls-and-physics.md`): 80 x 40 yd plus 10 yd end zones, a 1 yd apron inside the walls, walls 3 m tall all around, and no wall moves within 2 m of a corner. Concept art sets the mood; it does not change the field.
- **The playing surface stays neutral:** worn, desaturated turf with off-white lines. No team color on the turf and no big logo at midfield, or players in that color blend into the field. Team colors go on walls, murals, signs and lights.
- **Wall surfaces must read as their type**, because they change gameplay: concrete or brick (wall moves allowed), padded billboards (wall moves allowed, fictional sponsors only), chain-link (no wall runs; players bounce off). A player must be able to tell from the camera which walls he can run on. GDD 10 also lists riveted steel plates for the Wreckers arena, which GDD 04 doesn't name as a wall type; the game-designer decides which type it counts as.
- **Lighting:** dusk or night, warm floodlights and string lights, one shadowed light for Steam Deck (GDD 14). Baked lighting where possible.
- **Crowd:** low-poly or billboard spectators above the walls (fire escapes, containers, rooftops), never on the field.
- **Home arenas** (GDD 10): Wreckers in a rust-belt steel mill yard (brick, rail cars, sparks); Bandits on a seaside boardwalk at night (neon arcade signs, Ferris wheel). 
- **The Bandits arena concept drifted from GDD 10** (a CEO decides): it is a rooftop lot at sunset with painted concrete mural walls, teal turf with coral slashes and a raccoon logo at midfield. GDD 10 asks for night, padded neon billboards and chain-link toward the beach. The teal turf and midfield logo also break the neutral-surface rule above. Use it for mood (murals, lights, crowd placement) only.

## 6. Logos and type

- **Flat vector, thick dark outlines, limited palette, strong silhouette at 64 px** (GDD 10). Both primary logos read at 64 px as shapes, but their background detail (the Wreckers skyline and brickwork, the Bandits boardwalk) turns to noise at that size; simplify it in the vector cleanup.
- Logos are not final until a CEO approves them; this page doesn't approve any.
- **AI never makes letters.** Logos are generated without text. Wordmarks and jersey numbers are set by hand in open-license fonts: Wreckers in Anton or Bebas Neue, Bandits in Bungee.
- The winning logo is cleaned up in a vector tool (Inkscape trace plus manual fixes) and recolored to the exact palette hex values before it ships.
- Team names and logos need a trademark search before they go on a store page (GDD 10 and 18).

### UI look: Molten Steel (picked by Tim, 2026-12-15, issue #788)

Mock-ups, sources and full notes: `art/concept/ui-style-frames/` (look B). Menus and HUD are rebuilt to this look in #794-#797. The shared theme, fonts and how a screen uses them: `assets/ui/theme/README.md` (#794).

- **Panels and buttons:** steel plates (`#4A5057` to `#2B2F33` to `#1E2124` gradient) with a light top bevel, dark bottom edge, rivets and chamfered corners, slanted about 8 degrees forward. Team blocks carry their team colour as a stripe under the plate.
- **Focus:** the focused item is the loudest thing on screen: a glowing molten bar (`#FF9A3C` to `#E8590C` to `#9C2E00`) with a light edge, bigger than the rest. Molten `#FF6A13` to `#FFB000` is also the play clock, the Yeet Meter, hot routes and alerts.
- **Type:** Russo One for headlines and menu items, Black Ops One for scores, clocks and down and distance, Oswald 500 for small text and prompts (all SIL OFL 1.1; ship the licence texts). Big headlines and callouts are chrome (white to steel gradient) with a molten glow. Team wordmarks keep their own fonts (above).
- **Colours:** soot `#0D0E10` backgrounds, rivet silver `#A7ADB2` for unfocused text, team hex values exactly as in section 2.
- **Layout:** the play-call screen holds the full scoreboard between plays; during a play the HUD is only a small score bug with a thin Yeet Meter, the turbo arc, receiver icons (steel diamonds) on pass plays and short callouts. Button prompts sit in a bottom bar on every screen.
- **Motion and sound:** plates slam in with a small shake, sparks fly off the focused item when focus moves, the play clock glows hotter under 10 s, callouts stamp in with a white-hot slash. Metal clank on focus, slam and hiss on confirm, forge whoosh on callouts.
- **Both teams:** the molten look leans Wreckers. Bandits-owned screens (their home menus, their callouts) may swap the molten glow for a teal glow; the plates and type stay the same.

## 7. Never

- No NFL, EA or real team names, logos, playbook names, stadiums or player likenesses, and no prompts that name them (`AGENTS.md`).
- No real brand names on billboards: fictional sponsors only.
- No raw Mixamo FBX or other raw downloads in the repo; only the exported `.glb` (`AGENTS.md`).
- No AI-generated text in shipped art.
- No asset ships without its prompt and chosen output logged in `art/prompts/` (Steam AI disclosure).

## 8. Reference sheet

What is already in the repo, with the Art Director's verdict. **Keep** = use as is for its purpose; **mood only** = use for feel, not as a spec; **redo** = make again before it ships. Logos and uniform or arena looks still need a CEO.

| File | Verdict | Notes |
| --- | --- | --- |
| `art/concept/Athletic Character Turnaround Reference.png` | Pose only; redo before Meshy | Use for the A-pose only. The proportions are too slim and realistic for the section 3 target. The baggy striped joggers hide the leg shape; for the Meshy base body, regenerate with fitted shorts or tights. |
| `art/concept/Steel Alley Wreckers Uniform Sheet-1.png` | Mood only | Gets the team's feel (riveted plates, molten-orange panels); drifts from the GDD 10 spec (section 4). |
| `art/concept/Boardwalk Bandits Uniform Collection-2.png` | Mood only | Good contrast with the Wreckers; drifts from the GDD 10 spec (section 4). |
| `art/concept/Neon Raccoon Boardwalk Arena.png` | Mood only | Murals, lights and crowd above the walls are right; teal turf, midfield logo, sunset and mural walls drift from GDD 10 (section 5). Not to scale. |
| `assets/ui/logos/Molten Wrecking Ball Shield.png` | Keep, simplify in cleanup | Flat vector, thick outlines, reads at small sizes; simplify the skyline and brickwork. |
| `assets/ui/logos/Riveted Molten Steel W Logo.png` | Keep | Bevel-shaded rather than flat; intended, as its prompt asks for a slight bevel. |
| `assets/ui/logos/Boardwalk Bandit Raccoon Emblem.png` | Keep, recolor in cleanup | Reads well; the taupe and grey fur are off-palette, so recolor to the Bandits hex values. |
| `assets/ui/logos/Mischievous Raccoon Football Emblem.png` | Keep, recolor in cleanup | Recolor to the palette like the primary. |

The prompts behind these are logged in `art/prompts/2026-12-07-team-concept-art.md`. The prompt library is `art/prompts/README.md`.

## 9. Not covered yet

Texture and material rules (resolution, texel density, painted vs. PBR), triangle counts per LOD level, crowd and prop budgets, VFX and UI icon style, and a screenshot test from the gameplay camera. The Art Director and Technical Artist add these before the vertical slice.

## 10. Review checklist (Art Director)

For every visual asset or PR, check:

- [ ] Matches the style pillars (section 1): readable, street, stylized, arcade.
- [ ] Uses the exact team hex values; the two teams read apart by brightness (matchup rule), not only by hue.
- [ ] Uniforms map onto the shared jersey's mask regions (or a planned decal).
- [ ] Characters: built on the shared base body and skeleton, 1.83 m reference, 20k to 30k triangles with LODs.
- [ ] Arenas: field and walls match the arena data; wall types read correctly from the camera; the turf is neutral.
- [ ] Characters read big, bulky and exaggerated (section 3) and nobody wears a helmet (decision 0020).
- [ ] No AI-made text; wordmarks and numbers use the team fonts.
- [ ] Nothing from the "Never" list (section 7).
- [ ] Prompt, tool, date and chosen output logged in `art/prompts/` (`log-asset-prompt` skill).
- [ ] Binaries are Git LFS pointers; no `.fbx`.
- [ ] Logos, team names, uniforms and arena looks: a CEO has signed off.
