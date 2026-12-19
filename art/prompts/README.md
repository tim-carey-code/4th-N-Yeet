# Prompt library

Reusable prompts for the game's AI-made art, plus the log of every AI asset that ships. The look these prompts aim for is in the art bible (`art/bible.md`); the original prompts and per-team values are in `docs/gdd/10-teams-logos-uniforms-and-asset-prompts.md`.

## How to log an asset

Every player-facing AI-generated asset gets a log entry here, for the Steam AI content disclosure (`AGENTS.md`). Use the `log-asset-prompt` skill. In short:

- One file per asset: `art/prompts/<asset-type>/<asset-name>.md`, for example `art/prompts/logos/wreckers-primary.md`.
- Record the **date**, the **tool** (and plan, for Meshy), **where it is used**, the **licence note**, the **exact prompt** (and any reference images by path), the **seed** if the tool shows one, and the **chosen output** with why it won.
- Meshy free-plan output is CC BY 4.0 and needs a credit; a paid plan gives private ownership (GDD 13). Spending money on a plan needs both CEOs.
- Logos, team names, uniforms and arena looks are not final until a CEO signs off.
- CI enforces this (`tools/ci/check_asset_prompts.sh`): a PR that adds or changes a file under `assets/` fails unless a log here names the file (by path, by file name, or by a folder above it) or the file is in `tools/ci/asset_prompt_allowlist.txt`. The allow-list is only for assets that are not AI-generated (fonts, Blender-built clips). `.import`, `.uid`, `.tres`, `.gdshader` and `.md` files are skipped. Moved or renamed assets are checked too, so update the log to the new path. The file-name match is loose for generic names (`icon.png`, `albedo.png`): any log that mentions that name passes every file with it, so prefer logging the full path. Run it before pushing with `tools/ci/check_asset_prompts.sh origin/main`.

Older entries: `2026-12-07-team-concept-art.md` (the first logos and concepts; written before this layout, kept as is).

**Settings that worked:** none recorded yet. The first batch didn't log the exact prompts, seeds or settings (see that file). From now on, note in each log entry what worked and what didn't, and copy anything reusable into the templates below.

## Rules for every prompt

- Say **"fictional"** and use only our own team names. Never name the NFL, EA, a real team, stadium, player or brand, and add "no real brands" to the prompt.
- **No text in the image.** End with "no text" or "no extra text"; wordmarks and numbers are made by hand (art bible, section 6).
- Paste the **exact hex colors** from the art bible; don't describe colors loosely.
- Keep the shared style phrase so outputs match: **"stylized realism like a modern arcade sports game"** for characters and arenas, **"bold flat vector style, thick black outlines"** for logos.
- Make 8 to 20 candidates in both GPT image generation and Gemini, then a CEO picks (GDD 10).

## Templates

Fill the `[BRACKETS]`. Per-team values for the two launch teams are in GDD 10.

### Team logo (primary or secondary mark)

```text
Sports team logo for a fictional street football team, the [TEAM NAME]. [MASCOT OR SYMBOL, ONE SENTENCE], set inside [BADGE SHAPE]. Bold flat vector style, thick black outlines, clean geometric shapes, strong silhouette that reads at 64 pixels. Limited palette: [COLOR NAME #HEX], [COLOR NAME #HEX], [COLOR NAME #HEX], [COLOR NAME #HEX]. No text, no letters, no gradients, no photorealism, plain white background. Original design, not based on any real team's logo.
```

### Uniform concept sheet

```text
Uniform design sheet for a fictional 7-on-7 street football team, the [TEAM NAME]. Show front and back views of a home jersey and an away jersey side by side as flat-lay orthographic illustrations on a plain light gray background. Home: [HOME DESCRIPTION WITH #HEX COLORS]. Away: [AWAY DESCRIPTION WITH #HEX COLORS]. Short-sleeve athletic jersey cut, matching pants, socks and headband. Large plain block numbers front and back. Clean vector illustration, even lighting, no real brands, no logos from real teams, no extra text.
```

The numbers in the sheet are for mood only; shipped numbers come from the hand-made number atlas (art bible, sections 4 and 6). Check the result against the written uniform spec in GDD 10, not only against the mood; the first sheets drifted from it (art bible, section 4). The design must map onto the shared jersey's mask regions.

### Home arena concept art

```text
Concept art, wide high-angle establishing shot of a walled street football field inside [SETTING]. Painted turf field with bold yard lines, 10-foot walls of [WALL MATERIALS] all around, a small crowd watching from rooftops, stacked containers and fire escapes, [LIGHTING]. Stylized realism like a modern arcade sports game, saturated colors on the walls and lights, worn desaturated turf with off-white lines, team colors only on walls and murals, no logo on the field, readable layout from above, no players, no text, no real brands.
```

Name at least one wall-run surface (concrete, brick or padded billboard) and one chain-link section, so the wall types read (GDD 04).

### Base player character (for Meshy)

Big, bulky and exaggerated, per `art/bible.md` section 3 (Haymaker, #782). The slimmer prompt used for the first base body is kept in `characters/base-player-body.md`.

```text
Full-body character reference sheet of a huge, heavily muscled male street football player for a fictional arcade game, front view and side view, A-pose with arms held 45 degrees away from the body, feet shoulder width apart, neutral expression, short hair, bare head, plain gray fitted compression tank top, fitted athletic shorts above the knee, plain unbranded chunky high-top sneakers. Exaggerated stylized proportions: extremely broad shoulders and a deep barrel chest, thick neck and traps, oversized upper arms, forearms and hands, narrow waist, powerful thighs and calves, a normal-sized head that looks small on the wide frame, about seven heads tall. Chunky, clean, stylized 3D game character with simple painted-looking shapes, not photoreal. No helmet, no shoulder pads, no logos, no accessories, no text, no real brands. Even studio lighting, no shadows, plain white background, entire body visible from head to feet, arms and hands clearly separated from the torso, fingers slightly spread.
```

### Head bust (for Meshy, joined to the base body in Blender)

```text
Head and neck bust of an athletic male street football player for a fictional game, front view, [HAIR], [FACIAL HAIR], [SKIN TONE], neutral expression, same lighting as a full-body character reference sheet: even studio lighting, no shadows, plain white background. Stylized-realistic proportions like a modern arcade sports game. No helmet, no accessories, no text, no real brands.
```

No helmet-on versions are needed: nobody wears a helmet (decision 0020).

### Meshy image-to-3D settings

- Input: the **front view** only, cropped to the character.
- Pose: **A-pose** if offered.
- Polycount: mid-range; the target after Blender cleanup is **20k to 30k triangles** (GDD 13).
- Note the **plan** in the log entry (licence).
- Then follow the character pipeline in GDD 13 (Blender cleanup, shared rig, `.glb` to `assets/characters/`). Raw downloads stay out of the repo.

### Props and billboards

```text
[PROP], single object, [MATERIAL AND WEAR], stylized realism like a modern arcade sports game, plain white background, even lighting, no text, no real brands.
```

Billboards use **fictional sponsors** only; any sponsor name is set by hand afterwards, not by AI.

### New league teams (Alpha)

Reuse the logo and uniform templates with a new name, mascot, setting and 4-color palette. New teams and palettes are a CEO decision, recorded by the game-designer in GDD 10 and `data/teams/`; the art bible then lists the palette. Check it reads apart from every other team in brightness, not only hue.
