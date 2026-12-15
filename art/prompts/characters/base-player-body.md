# Base player body (pipeline proof, issue #34)

- **Date:** 2026-12-08
- **Tool:** input image made with GPT; Meshy image-to-3D on Tim's paid plan (35 credits)
- **Used in:** `assets/characters/base_player.glb`, the shared base body for every player
- **Licence note:** Meshy paid plan gives private ownership, so no credit needed. Skeleton and the idle and jog clips are Mesh2Motion CC0 (not AI generated).
- **Status:** superseded by `base-player-body-bulky.md` (issue #793). It was in the repo as a pipeline proof. Meshy task id was not recorded (can be added from Meshy history).
- **Meshy share link:** https://www.meshy.ai/s/o4zqhQ (supplied by Tim; the short code is probably a share code, not the task id) The input image is not in the repo.

## Prompt

Template "Base player character (for Meshy)" from `art/prompts/README.md`:

```text
Full-body character reference sheet of an athletic male street football player for a fictional game, front view and side view, A-pose with arms at 45 degrees, neutral expression, short hair, plain gray fitted tank top, fitted athletic shorts, plain unbranded sneakers, no helmet, no logos, no accessories, no text, no real brands. Stylized-realistic proportions like a modern arcade sports game. Even studio lighting, no shadows, plain white background, entire body visible from head to feet.
```

Meshy input: the front view of the GPT image (A-pose, gray tank top, dark fitted shorts, white shoes, plain white background).

## Chosen output

`Meshy_AI_Athletic_Neutral_Stance_20261208_texture.glb` (raw download, kept outside the repo). Meshy task id: unknown. Processed with `tools/blender/clean_character.py` and `tools/blender/rig_character.py`.
