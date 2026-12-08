# Jumbotron (end-zone scoreboard, issue #218)

- **Date:** 2026-12-08
- **Tools:** Gemini (concept image), then Meshy image-to-3D on Tim's paid plan (confirmed by Tim, 2026-12-08). Credits spent and Meshy task id: not recorded.
- **Used in:** `assets/arenas/jumbotron.glb`, one at each end of every arena, built by `_build_jumbotrons()` in `scenes/match/arena_dressing.gd`.
- **Licence note:** Meshy paid plan gives private ownership, so no credit is needed (GDD 13). Checked the renders for marks: gunmetal steel frame, yellow corner bumpers, speaker pods, blank screen, no logo, text or real brand.
- **Status:** in the game.

## Prompt

Step 1, Gemini image generation. Tim used the concept prompt written in issue #218:

```text
Stylized semi-realistic 3D game prop of a rugged urban street-football arena jumbotron scoreboard mounted on twin riveted dark steel support girders, thick industrial gunmetal steel frame with protective corner bumpers, side speaker pods, and a clean blank dark matte rectangular screen face in the center, chunky bold silhouette, painted stylized PBR look, isolated centered full-object view on a plain solid light-grey background, slight three-quarter front angle, even soft studio lighting, no text, no numbers, no letters, no logos, no background scenery.
```

Step 2, Meshy image-to-3D: the Gemini image as the only input, no text prompt, default settings ("I hit generate", Tim, 2026-12-08). The concept image itself is not in the repo. Seed and task id not recorded.

## Chosen output

Raw download `scoreboard.glb` (36.2 MB, 1,076,852 triangles, about 1.9 m wide, one 2048 px base colour texture, no normal or ORM map), kept outside the repo on Tim's machine. It was the only generation supplied.

`tools/godot/clean_prop.gd` could not reach the 6,000-triangle budget: Meshy's UV atlas has about 96k seam vertices and Godot's simplifier keeps every seam, so it stopped at 7,496 to 8,412 triangles. Processed instead with `tools/art/bake_prop.py` (defaults): decimated to 5,800 triangles, new xatlas UVs, base colour re-baked from the raw texture at 1024 px, hard edges over 40 degrees kept, 14 m wide, base on Y = 0, front on +Z, 1.7 MB. The close-up render showed clean steel, rivets and yellow bumpers with no speckles.

**What worked:** for Meshy props with a hard budget, bake to a fresh atlas rather than simplifying the Meshy UVs.
