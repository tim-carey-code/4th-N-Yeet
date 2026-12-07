# Art, animation and audio pipeline

Every character flows through one fixed path: concept image, Meshy 3D model, Blender cleanup, one shared rig, Godot. The rule that saves the project: **all players share one skeleton and one base body**, so every animation works on every player and customization is just swapping parts and colors.

**Character pipeline**

1. **Concept** in GPT or Gemini (prompts in the teams section). Art Director agent checks style consistency; a CEO approves.
2. **Meshy image-to-3D.** Use a paid plan: paid plans give private ownership, while free-plan models are CC BY 4.0 and require crediting Meshy ([Meshy licensing](https://help.meshy.ai/en/articles/9992001-can-i-use-my-generated-assets-for-commercial-projects)).
3. **Blender cleanup** (scripted by the Technical Artist agent where possible): fix scale (meters, 1.83 m reference), A-pose, decimate or retopologize to 20k to 30k triangles, fix normals, clean UVs, bake textures, split into body / head / hair / gear meshes, add lean and heavy blend shapes to the base body.
4. **Rig** with Mixamo's auto-rigger or Mesh2Motion. Do this once for the base body; heads and gear are weighted to the same skeleton.
5. **Export .glb** to `/assets/characters/`. Godot imports with a humanoid bone map, which lets clips from Mixamo, Mesh2Motion and Blender all retarget to the one skeleton.
6. **In Godot:** an AnimationTree with a state machine (locomotion, actions, reactions), blend spaces for run speed and direction, and root motion off for gameplay moves (code drives position, animation sells it).

**Animation sources and licenses**

- **Mixamo:** free and royalty-free inside your game, but the raw animation files cannot be redistributed ([Adobe Mixamo FAQ](https://community.adobe.com/t5/mixamo-discussions/mixamo-faq-licensing-royalties-ownership-eula-and-tos/m-p/13234775)). Keep the repo private.
- **Mesh2Motion:** open source, animation library released as CC0 (usable commercially, no credit needed) ([GameFromScratch](https://gamefromscratch.com/mesh2motion-free-open-source-animation-app/)).
- **Blender hand-keying:** for moves no library has (wall runs, wall catches, wall throws, hurdles over a diving player).
- **Worth testing:** phone-video motion capture tools for football-specific moves, recorded by you and Nick in a backyard.

**Animation list for 1.0** (about 120 clips)

| Group | Clips | Likely source |
| --- | --- | --- |
| Locomotion | Idle, stance (3-point, 2-point, QB), jog, run, sprint, turbo sprint, backpedal, shuffle, cuts left/right, stop | Mixamo, Mesh2Motion |
| QB | Take snap, shotgun catch, 3-step and 5-step drop, throw short/long/on the run, pump fake, pitch, handoff, scramble | Mixamo + Blender edits |
| Receiving | Hands catch, over-shoulder, jump catch, diving catch, one-hand catch, drop, wall catch | Mixamo + Blender |
| Carrier moves | Juke L/R, spin, stiff arm, hurdle, truck, dive, lateral pitch, style versions of each | Blender, some Mixamo |
| Wall | Wall run L/R, wall jump, wall plant, wall throw | Blender (custom) |
| Line | Pass block, run block, pancake, rush moves (swim, bull rush) | Mixamo + Blender |
| Defense | Wrap tackle, big hit, dive tackle, tackle from behind, strip, swat, interception, wall pin | Mixamo + Blender |
| Reactions | Get tackled (front, side, back), get trucked, fumble, get up (front, back) | Mixamo + ragdoll |
| Celebrations | 8 to 12 TD celebrations and taunts | Mixamo |

**Audio pipeline**

- **Reaper** for editing, layering and mastering. One project template per sound group; export at 48 kHz, -1 dBTP peak.
- **Sound effects:** record foley (pads, ball slaps, grunts, sneakers on turf) plus royalty-free libraries with commercial game licenses. About 300 SFX for 1.0.
- **Announcer:** a script of about 400 short lines (big plays, scores, players' nicknames, team intros). Record yourselves or a hired voice actor. If you use AI voice, use a service whose license allows commercial games and include it in the Steam AI disclosure.
- **Music:** 8 to 12 tracks (menus, play select, stadium loops). Options: commission an artist, license a library, or AI music with a commercial license (also disclosed). Get written licenses in every case.
- **Crowd:** layered ambience that swells with the play, plus reaction stingers.
- **Godot audio buses:** Master, Music, SFX, Announcer, Crowd, UI. Music ducks under the announcer. Each bus maps to a volume slider in options.
