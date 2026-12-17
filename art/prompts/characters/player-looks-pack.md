# Player looks pack: heads, hair styles and headwear (issue #891)

- **Date:** 2026-12-16 (cap: 2026-12-15)
- **Tool:** reference images from an AI image generator, made by Tim from the prompts in this file (which generator, and his exact final wording, were not recorded); Meshy image-to-3D on Tim's paid Pro plan
- **Used in:** `assets/characters/looks/*.glb`, worn on the Head bone by `PlayerLook` (heads: swapped in for the base head by `PlayerLook.apply_face`) (data in `data/players/player_look_tuning.tres`)
- **Licence note:** Meshy paid plan gives private ownership, so no credit needed.
- **Processing:** `tools/blender/fit_head_piece.py` (weld, decimate, cut extra parts by colour, fit to the base head, 512 px textures). Settings for each piece are in its `PIECES` table. Heads: `tools/blender/fit_head.py` (decimate, fit to the base skull, keep the base neck, copy its skin weights, 1024 px textures; settings in `HEADS`), skin masks from `tools/art/bake_skin_mask.py`.

## Prompts

Every image prompt ended with the same style line:

```text
Chunky, clean, stylized 3D game asset with simple painted-looking shapes, not photoreal. Even studio lighting, no shadows, plain white background, no text, no logos, no real brands.
```

| Piece | Image prompt (before the style line) |
| --- | --- |
| cap | Tim's own Meshy model from 2026-12-15 (`Meshy_AI_model_20261215_texture`), prompt not recorded |
| beanie | A single plain knit beanie hat, item only, no head inside it, three-quarter front view, chunky ribbed knit with a folded cuff, plain solid light gray, no logo, no pom-pom. |
| headband | A single plain athletic sweatband headband, item only, a thick terry cloth ring seen from three-quarter front, plain solid light gray, no logo. |
| durag | A single plain silky durag, item only, shaped as if worn on an invisible head, three-quarter back view showing the tied back and the two long tails hanging down, plain solid light gray, no logo. |
| hair_afro | A single stylized hair piece only, no head or face: a big round afro, shaped as a shell that sits on top of an invisible bald head, three-quarter front view, very dark brown, chunky clumped shapes. |
| hair_mohawk | A single stylized hair piece only, no head or face: a tall mohawk strip running front to back, shaped to sit on an invisible shaved head, three-quarter side view, very dark brown, chunky spiked clumps. |
| hair_flat_top | A single stylized hair piece only, no head or face: a tall flat-top haircut with a squared flat top and short sides, shaped as a shell for an invisible head, three-quarter front view, very dark brown. |
| hair_dreads | A single stylized hair piece only, no head or face: shoulder-length dreadlocks hanging from a crown, thick chunky locs, shaped for an invisible head, three-quarter back view, very dark brown. |
| hair_spiky | A single stylized hair piece only, no head or face: short spiky hair with chunky upward spikes, shaped as a shell for an invisible head, three-quarter front view, very dark brown. |
| hair_curly | A single stylized hair piece only, no head or face: short tight curly top with faded sides, shaped as a shell for an invisible head, three-quarter front view, very dark brown. |
| head_a (Face.STUBBLE) | Head and thick neck bust only, cut off flat at the base of the neck, no shoulders, front view, a huge male street football player's head that looks small on a wide frame, square jaw, short stubble beard, confident neutral expression, bald shaved head, medium skin. |
| head_b (Face.CLEAN) | Head and thick neck bust only, cut off flat at the base of the neck, no shoulders, front view, a young male street football player, lean face, high cheekbones, clean shaven, slight smirk, bald shaved head, medium skin. |
| head_c (Face.BEARD) | Head and thick neck bust only, cut off flat at the base of the neck, no shoulders, front view, a grizzled veteran male street football player, broad nose, thick full beard, heavy brow, calm expression, bald shaved head, medium skin. |

## Meshy runs (2026-12-16, through the Meshy API)

Image-to-3D, standard model, textured, PBR on, 2k textures. 30 credits each (reported by Meshy per task).

| Piece | Meshy task id |
| --- | --- |
| beanie | 01a2811e-385b-765c-a032-8667ea50556c |
| headband | 01a2811e-79c8-76b8-9366-d513cc5c60b6 |
| durag | 01a2811e-0572-702f-a63b-ecb88b454d7f |
| hair_afro | 01a2811e-c9fc-763a-a6d9-cc1d126f9bf7 |
| hair_mohawk | 01a2811e-1292-7610-989b-a1d2794800c8 |
| hair_flat_top | 01a2811e-1e2a-70fe-a505-1b81eb2eba19 |
| hair_dreads | 01a2811e-f537-740f-ace6-015eed4f6af2 |
| hair_spiky | 01a2811e-4551-701f-a429-d4411ac19ed2 |
| hair_curly | 01a2811e-60c0-708d-9993-ca444b7962eb |
| head_a | 01a2811e-6df1-7542-b776-8811bf2cbe3f |
| head_b | 01a2811e-29d2-73d7-a41b-c454b6a7d5bb |
| head_c | 01a2811e-5310-776e-9e5b-b2bc179102cd |

## Chosen output

Each run's only output was kept. Meshy added a plain mannequin head under the afro, mohawk and durag, and a face under the dreadlocks; the fit script cuts those away. The heads came with painted short hair, which keeps its painted colour (the skin mask leaves it out). Raw downloads are kept outside the repo.
