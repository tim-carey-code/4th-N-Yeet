# Base player body (pipeline proof, issue #34)

- **Date:** 2026-12-08 (Meshy generation, from the download's filename)
- **Tool:** Meshy image-to-3D on Tim's paid plan. The tool that made the input image is not recorded yet.
- **Used in:** `assets/characters/base_player.glb`, the shared base body for every player
- **Licence note:** Meshy paid plan gives private ownership, so no credit needed. Skeleton and the idle and jog clips are Mesh2Motion CC0 (not AI generated).
- **Status:** in the repo as a pipeline proof. **Not complete for the Steam disclosure:** the input image, its tool and prompt, and the Meshy task id and credits are still needed from Tim.

## Prompt

Not recorded yet. The planned concept prompt was the template "Base player character (for Meshy)" in `art/prompts/README.md`; whether it was used is not confirmed.

## Chosen output

`Meshy_AI_Athletic_Neutral_Stance_20261208_texture.glb` (raw download, kept outside the repo). Processed with `tools/blender/clean_character.py` and `tools/blender/rig_character.py`.
