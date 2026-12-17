# Characters: pipeline proof (issue #34)

Owner: technical-artist. This page is the working recipe for taking one player from concept to a `.glb` that plays an animation in Godot 4.7.2. The design side is in `docs/gdd/13-art-animation-and-audio-pipeline.md` (Character pipeline); the look is in `art/bible.md` section 3. Keep notes on what broke at the bottom, so the next characters are faster.

Status: the first model is cleaned, split and rigged with idle and jog (2026-12-08). The `.glb` is committed and both clips were checked playing in Godot 4.7.2 (see the notes). Still to do: the Meshy task id for the prompt log.

## Targets (from the issue)

- 1.83 m tall, in meters, feet on the floor, A-pose.
- 20k to 30k triangles in total.
- Normals fixed, UVs clean, textures baked.
- Separate meshes: body, head, hair, gear.
- One shared humanoid skeleton. Heads and gear weight to the same skeleton.
- Imports into Godot with the humanoid bone map and no errors; one locomotion clip plays.

## Meshy credit budget

Tim has a paid Meshy plan with 1200 credits. Keep this proof under about 200 credits and log every spend in the table at the bottom (the button shows the cost before you confirm; copy that number, do not trust any guess in this page). Retexture and remesh runs cost credits too. Do not enable auto-rig or animation in Meshy: we rig once on the shared skeleton.

## Steps

### 1. Concept (needs a CEO)

`art/bible.md` section 8 says the existing turnaround reference has baggy joggers that hide the leg shape and must be redone before Meshy. Generate the base player in GPT or Gemini with the "Base player character (for Meshy)" template in `art/prompts/README.md` (fitted shorts, no helmet, A-pose, plain white background). Make 8 to 20 candidates, drop the best into `art/concept/` (Git LFS) and a CEO approves one. The Art Director agent checks it against the art bible.

Paste the exact prompt, tool and date into `art/prompts/characters/base-player-body.md`.

### 2. Meshy image-to-3D

1. Crop the approved front view to the character, plain background.
2. Meshy, Image to 3D. Mid-range polycount, A-pose if offered, PBR textures on.
3. Pick the best result and download it as `.glb`. Keep the download outside the repo (it is a raw download).
4. Log the plan (paid), the date, the credits spent and the chosen output in the prompt log. The task id from Meshy is the closest thing to a seed.

### 3. Blender cleanup

Needs Blender 4.2 or newer (5.x works). Paths may be relative to where you run the command. If Blender is a Flatpak, it only sees folders you grant, for example `flatpak override --user --filesystem=home org.blender.Blender`, and the binary is run as `flatpak run org.blender.Blender`. From a terminal, with the raw Meshy file as input:

```
blender --background --python tools/blender/clean_character.py -- \
  --input ~/meshy/base_player_raw.glb --output ~/meshy/base_player_clean.glb
```

The script scales to 1.83 m, puts the feet on Z=0 and the model centered, applies transforms, welds the seam vertices (without this, decimating tears the mesh into pieces; found on the first Meshy model with Blender 5.3), decimates toward 25k triangles, recalculates normals, and prints a report (triangles, height, UV and material check, separate objects). Add `--report-only` to only measure.

It does not split the model or bake. `tools/blender/split_character.py` splits body, head and hair (same arguments, `--input` and `--output`). The rest is by hand:

- Split, only if the script's cut is wrong or there is gear: Edit mode, select the parts, `P` then "Selection", and name the objects `Body`, `Head`, `Hair`, `Gear_*`. Keep the head's neck seam where the shared base body will join it.
- A-pose: if Meshy returned a T-pose or a loose pose, fix it before rigging (arms about 45 degrees down).
- Bake: if the textures are spread over many materials, bake them to one base color atlas per mesh (2048 px for the body).
- Lean and heavy blend shapes belong to the shared base body and come after this proof.

Save the `.blend` outside the repo for now, and note any manual step you had to repeat so it can be scripted.

### 4. Rig on the shared skeleton

First choice is Mesh2Motion (CC0 rig and clips, can export `.glb` directly): load the cleaned `.glb`, pick the human skeleton, place the markers, bind, export. Check what pose its rigging step wants. Only the rig and animation exports are CC0; its sample preview characters are not, so never export or commit those (project memory, licensing notes). Fallback: Mixamo auto-rigger, converted in Blender and exported as `.glb`. Never commit a Mixamo FBX or other raw download.

The skeleton chosen here becomes the shared skeleton for every player. Changing it later affects every player, and the role file says to ask a human first, so record the choice in the notes below.

### 5. Export and import in Godot

1. Export `.glb` to `assets/characters/base_player.glb` (Git LFS tracks it via `.gitattributes`; run `git lfs install` once).
2. Open the project in Godot 4.7.2 and check the file imports with no errors. No separate bone map file is saved: the rig script already names the bones after the Godot humanoid, so none is needed. Commit the `.glb.import` file Godot writes.
3. Triangle and bone checks run in CI: `tests/assets/characters_test.gd` loads every `.glb` in this folder and fails if the triangle total is over 30k, the skeleton is missing, or the humanoid bones are not named after the bone map.

### 6. One locomotion clip

Take the idle or run clip from the Mesh2Motion CC0 library (or Mixamo, retargeted and exported to `.glb`; never commit the raw FBX). Put the clip in `assets/animations/` as a `.glb`, import it with the same bone map, then play it on the character with an AnimationPlayer and record a short GIF for the PR. Root motion stays off for gameplay moves.

## Notes: what broke

- 2026-12-08, Blender 5.3 cleanup: decimating the imported mesh tore it into 160 pieces. glTF splits vertices at UV seams; the script now welds them first.
- The Flatpak Blender runs from `/app/blender` and has a private `/tmp`, so pass full paths under your home folder.
- First Meshy model: one mesh, one material, already in A-pose, so no pose fix or bake. Tank top, shorts and shoes are part of the body surface (no separate gear mesh).
- Splitting is scripted in `tools/blender/split_character.py` (Body 21.4k, Head 1.7k, Hair 1.9k triangles). The cut edges are slightly jagged. Weight the whole mesh before splitting, so the seams deform together.

- Rigging is scripted in `tools/blender/rig_character.py` (steps 4 and 6 without the Mesh2Motion website). Shared skeleton: Mesh2Motion human (CC0), bones already renamed to the Godot humanoid names, so no bone map is needed for the character. Idle and jog clips are embedded in the `.glb`. Godot 4.7.2 imports it with no errors.
- A mesh named `Head` made Godot rename the `Head` bone, so rigged meshes are `BodyMesh`, `HeadMesh`, `HairMesh`.
- Fingers move with the hand (no finger weights yet).
- 2026-12-13, issue #719: the rig step had left every hand vertex on the hand bone, and its finger chains sat about one finger over from the mesh fingers (the index chain outside the hand, the little finger with none) and short of the knuckles. `tools/art/skin_fingers.py` finds the five fingers on the mesh, slides each chain (without turning it, so clip rotations keep their meaning) down the middle of its finger, moves the embedded clips' constant chain-root translation keys with it, and weights the fingers. Run it once after `rig_character.py` if the model is ever re-rigged. Before/after: `demos/issue-719-finger-skinning.png`.
- On screen in Godot 4.7.2 (2026-12-08, Compatibility renderer): `Idle_A` and `Jog` play with no skin stretching or tearing. Feet touch the floor in idle and in the jog's planted steps.
- The skin looks glossy under a plain sun and ambient light. Not changed here; check the roughness map and material when the look is tuned.
- The `.glb` clips carry no loop mode; it is set in `base_player.glb.import` (see Clips below).

## Clips (issue #125)

All Mesh2Motion CC0 (library commit `342da14`), added by `tools/art/add_clips.py` after `tools/blender/decode_clips.py`. No root motion: game code moves and turns the player.

| Clip | Length | Loops | Source and edits |
| --- | --- | --- | --- |
| `Idle_A` | 3.08 s | yes | `idle-a`, unchanged. Longer than the 0.8 to 1.2 s budget: shortening it makes the breathing frantic. |
| `Jog` | 1.17 s | yes | `jog`, unchanged |
| `Sprint` | 0.83 s | yes | `sprint`, closing frame added |
| `Stop` | 0.75 s | no | No library clip: eases from the sprint pose through a low brace (`crouch-idle`) into idle |
| `Turn_Left_90`, `Turn_Right_90` | 1.0 s | no | `turn-left-90`, `turn-right-90`, sped up and with hip yaw removed: rotate the node 90 degrees while the clip plays |

## Meshy credit log

| Date | Action | Credits | Balance after |
| --- | --- | --- | --- |
| 2026-12-08 | Starting balance (Tim) | 0 | 1200 |
| 2026-12-08 | Image to 3D, base player | 35 | 1165 |

## Jersey colour mask (issue #127)

- The base player has one mesh surface and a fragmented Meshy UV atlas, so there is no painted mask. `tools/art/bake_jersey_mask.py` derives `base_player_jersey_mask.png` from the base colour texture by colour class (R grey tank = primary, G dark shorts = secondary, B white shoes = trim; shading detail comes from the base colour in the shader). Skin and hair stay unmasked.
- `jersey_mask.gdshader` + `scripts/art/jersey_material.gd` apply it to `BodyMesh` only. Colours come from `UniformColors` resources in `data/teams/uniform_*.tres`. Demo: `scenes/art/jersey_demo.tscn`.
- The mask is a stand-in. Real gear meshes with painted masks (#126) replace the PNG; the shader and parameters stay the same. Tank, shorts and shoes are the only regions the current model allows; shoulder yokes, stripes and numbers need #126.

## Gear meshes (issue #126)

- `tools/blender/make_gear.py` builds `base_player_gear.glb` (`Gear_Jersey`, `Gear_Helmet`, `Gear_Cleats`, about 4.9k triangles) and a 1024 px colour mask per piece. This is scripted placeholder geometry: no Meshy or other AI tool, no credits spent, so nothing to log in `art/prompts/`.
- `Gear.equip(character, colors)` (`scripts/art/gear.gd`) moves the pieces onto the character's skeleton and colours them with `jersey_mask.gdshader`. The helmet hides `HairMesh`.
- Not done: numbers, helmet logo decal, face mask variants, the Bandits wave stripe.

## The big, bulky body (issue #793, Haymaker)

`base_player.glb` is the Meshy "Iron Titan" body (a second generation, one clean mesh: a tank, shorts and shoes, no loose cloth), fitted to the same Mesh2Motion skeleton, with no helmet. The prompt is in `art/prompts/characters/base-player-body-bulky.md`. The skeleton keeps its **T-pose rest**, so the numbers in the ~115 move clips keep their meaning; `rig_character.py` turns the mesh's arms (about 7 degrees down) into that rest pose. To rebuild it (all headless, never in a live Blender session)

1. Convert the Meshy FBX to GLB and run `tools/blender/clean_character.py --target-tris 30000`.
2. `blender --background --python tools/blender/stretch_limbs.py -- clean.glb stretched.glb 1.5 1.45`. The body has a big torso on short legs and short arms; the move clips are keyed on longer limbs, and a foot or hand target the body cannot reach folds the knee or elbow. The legs are stretched 1.5x (ankle to waist), the arms 1.45x (deltoid to wrist, the hand keeps its size), then the whole body is scaled back to 1.83 m.
3. `blender --background --python tools/blender/rig_character.py -- --input stretched.glb --skeleton skeleton.glb --clips idle-a.glb jog.glb --output rigged.glb --joints titan2`. `--joints titan2` is the joint table for this body (`JOINT_SETS`, measured on the stretched model); the head is cut at 0.872 of the height so the tank's straps stay on `BodyMesh`, the only mesh the jersey mask recolours. (`--joints titan` is the first Titan generation, kept for reference.)
4. `python3 tools/art/add_clips.py rigged.glb decoded_dir` for Sprint, Stop and the turns.
5. `python3 tools/art/skin_fingers.py rigged.glb`. A splayed mesh pinky is held within 2 cm of the hand's plane so it does not sit where a held ball goes. Copy the three embedded textures out of the result next to it (`base_player_texture_0*.png`).
6. `python3 tools/art/bake_jersey_mask.py --shoes=base_player.glb:0.18 --grow=3` (the grow takes the cloth edge texels into the mask so the original tank texture does not show as a fringe; with `--shoes` only the shoe texels are trim, since light texels anywhere else are edge fringe). The tank is the primary colour, the shorts the secondary and the shoes the trim, all painted into the body texture and recoloured by `jersey_mask.gdshader`. No gear piece goes over it (`Gear.DRESS_PIECES` is empty) and nobody wears a helmet; the number is printed on the tank by the shader (`Gear._make_body_numberable`).
7. `blender --background --python tools/blender/moves/build.py -- base_player.glb assets/animations` and `build_tackle_wrap.py`. `moves/body_fixes.py` lists the per-clip clean-up this body needs (`soften` for one-frame arm pops, `plant` for the get-ups, `NO_ARM_CLEARANCE` and `NO_HAND_RETARGET` for clips that keep their keyed hands); `keyrig.TORSO_CLEAR` keeps hands and elbows out of the chest, and `keyrig.RETARGET` places each hand relative to the shoulder, scaled by the arm length. `max_hand_gap_m` in `motion_qa_tuning.tres` is 0.37 for the wide shoulders. Five clips (`style_hurdle`, `celebrate_shimmy`, `head_fake_left`, `head_fake_right`, `recover_scoop`) plus `get_up_prone` and `qb_dropback` turn Godot's import optimizer off, because it thins the planted foot's keys and the toes slide.
8. `python3 tools/art/body_shapes.py` writes the body's "lean" shape (a glTF morph target on `BodyMesh`) straight into `base_player.glb`, leaving the skeleton, clips and textures byte for byte as they were (#890). At weight 1 the Titan slims to a lean speedster: each vertex is pulled toward its bones by a share per bone (`LEAN` in the script), with the hands, shoes, neck and head kept, and the offsets blurred over nearby space so the tank, shorts and skin shells move together. Each body type's weight is `lean_by_body_type` in `data/players/player_look_tuning.tres`; `tests/scripts/player/body_shape_clearance_test.gd` checks the carried ball stays against the arm at every one. Re-run it after any rebuild of the body.

Ball numbers for this hand: `grip_palm_centre_m` is 0.05. Weight sets how wide a body stands (`RatingMapping.build_width_for`, `PlayerVisual.set_build`): width only, so linemen look heavier than skill players.

## On the match player (issue #124)

- `scenes/match/player_visual.tscn` holds `base_player.glb` and `PlayerVisual` (`scripts/player/player_visual.gd`), instanced in `player_capsule.tscn` as `Visual`. The capsule shape stays the only collision; the old capsule and nose meshes are gone. The controller already turns the body to face the move direction, so the model only needs animations.
- An AnimationTree blends `Idle_A`, `Jog`, `Sprint` by ground speed and scales playback so strides match speed. Numbers: `data/players/player_visual_tuning.tres`. The reference speeds (jog 4.2, sprint 5.8 m/s) are estimates from the clips (planted foot about 4.0 to 4.5 m/s in the jog); judge foot sliding by eye and tune.
- Airborne holds the pose (time scale 0); a dive drops to idle. No jump, tackled or dive clips exist yet, so those are stand-ins until clips are added.
- The team jersey colours apply to `BodyMesh` through `JerseyMaterial` (Match paints each player). Gear meshes (#126) are not equipped in matches. The number is printed on the body's own tank top: `Gear.dress` gives `BodyMesh` the rest-pose print coordinates and the digits (`Gear.PRINT_*` places them), so there is one surface to colour (#793).
