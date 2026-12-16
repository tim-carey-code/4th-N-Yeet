# Base player body, big and bulky (Haymaker, issue #793)

- **Date:** 2026-12-15
- **Tool:** reference image from an AI image generator (GPT or Gemini, Tim ran it; which one was not recorded); Meshy image-to-3D on Tim's paid plan
- **Used in:** `assets/characters/base_player.glb`, the shared base body for every player. It replaces the slim body from `base-player-body.md`.
- **Licence note:** Meshy paid plan gives private ownership, so no credit needed. Skeleton and the idle and jog clips are Mesh2Motion CC0 (not AI generated).
- **Credits spent:** not recorded (can be added from Meshy history).
- **Meshy task id:** not recorded. The download is `Meshy_AI_Iron_Titan_20261215_texture` (quad mesh, about 14k faces, textured, A-pose), kept outside the repo.

## Prompt

Image prompt (from the Haymaker docs, run by Tim). The front view went into Meshy.

```text
Full-body character reference sheet of a huge, heavily muscled male street football player for a fictional arcade game, front view and side view, A-pose with arms held 45 degrees away from the body, feet shoulder width apart, neutral expression, short hair, bare head, plain gray fitted compression tank top, fitted athletic shorts above the knee, plain unbranded chunky high-top sneakers. Exaggerated stylized proportions: extremely broad shoulders and a deep barrel chest, thick neck and traps, oversized upper arms, forearms and hands, narrow waist, powerful thighs and calves, a normal-sized head that looks small on the wide frame, about seven heads tall. Chunky, clean, stylized 3D game character with simple painted-looking shapes, not photoreal. No helmet, no shoulder pads, no logos, no accessories, no text, no real brands. Even studio lighting, no shadows, plain white background, entire body visible from head to feet, arms and hands clearly separated from the torso, fingers slightly spread.
```

## Chosen output

Tim picked the "Iron Titan" result over three bone-scaled variants of the slim body (issue #787, 2026-12-15). Processed with `tools/blender/clean_character.py`, `tools/blender/rig_character.py --joints titan`, `tools/art/add_clips.py`, `tools/art/skin_fingers.py` and `tools/art/bake_jersey_mask.py --shoes=...`. The recipe is in `assets/characters/README.md`.

## Second generation (2026-12-16)

The first "Iron Titan" mesh had loose, ragged cloth shells and no skin under the clothes, so it tore at the shoulders, armholes and shorts in play. Tim ran Meshy image-to-3D again from the same image, asking for one solid mesh with the clothing painted on the skin (no loose cloth, no gaps), a T-pose, symmetry on, about 30k quads, textures on. The result is `Meshy_AI_Iron_Titan_20261216_texture` ("Iron Titan NEW"; one mesh, about 14.5k triangles, a tank, shorts and shoes, kept outside the repo). Meshy task id and credits spent are not recorded.

It replaces the first generation as `base_player.glb`. It is processed with `tools/blender/clean_character.py`, `tools/blender/stretch_limbs.py`, `tools/blender/rig_character.py --joints titan2`, `tools/art/add_clips.py`, `tools/art/skin_fingers.py` and `tools/art/bake_jersey_mask.py`; the recipe is in `assets/characters/README.md`.
