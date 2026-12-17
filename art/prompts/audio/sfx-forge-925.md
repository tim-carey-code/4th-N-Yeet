# Forged sound effects, issue #925

- **Date:** 2026-12-17
- **Tool:** `tools/audio/forge/` (Python: numpy, scipy, pedalboard, pyloudnorm), deterministic. **No AI audio tool was used** for any file in this set, so nothing here needs the Steam AI content disclosure.
- **Used in:** the 33 forged cues of `data/audio/sfx_catalog.tres`, files in `assets/audio/sfx/` and `assets/audio/sfx/takes/`.
- **What it is:** each cue layers two to six real recordings from CC0 packs, plus original synthesized layers (falling-sine sub booms, chain-link click rattles, a sneaker squeak, an air horn, and the fire in `yeet_mode_loop` and `yeet_cash_in`), then compresses, saturates and limits the mix. The per-cue recipe is in `tools/audio/forge/recipes.py`.
- **Licence of the results:** the sources are CC0 1.0, so the forged files carry no attribution duty; the project's own edits and synthesis are dedicated CC0 like the earlier generated cues. Credit below is a courtesy.

## Where the sources come from

All sources come from one public collection, pinned to a commit: [Robj1925/free-sfx-library](https://github.com/Robj1925/free-sfx-library) at `813cc8a0956de622a273504a2d173e1462894e3b`. Its `LICENSE-NOTES.md` (read 2026-12-17) says every audio file is CC0 1.0, public domain or the Unlicense, and copies each pack's own licence text into `licenses/`. `tools/audio/forge/fetch_sources.py` checks out only the files below and checks each SHA-256 against `tools/audio/forge/sources.lock.json`. The source files are not stored in this repo.

| Key | Pack (author) | Licence as stated by the source | Recorded or synthesized |
| --- | --- | --- | --- |
| kenney | Impact Sounds (Kenney, kenney.nl) | CC0 1.0 (pack License.txt) | Recorded foley |
| bfh | 75 CC0 breaking / falling / hit SFX (rubberduck, OpenGameArt) | CC0 1.0 (collection licence; the pack is listed as CC0 on OpenGameArt) | Recorded |
| warfork | Warfork player voices (Team Forbidden) | CC0 1.0 (Warfork CC0 asset release) | Recorded efforts and grunts, no words |
| woosh | Micro Pack - Organic Wooshes (Ben Burnes) | Public domain, CC0 (pack readme) | Recorded |
| karoryfer | Karoryfer Samples drums (Big Rusty, Unruly, Swirly Drums) in the Stargate sample pack | CC0 1.0 (pack LICENSE) | Recorded acoustic drums and percussion |
| wyzowl | sfx-kit (Wyzowl) | CC0 1.0 (pack LICENSE) | Designed impacts, whooshes, booms |

## Per cue

Synthesis layers are not listed (see the recipe). "Takes" are separate renders that use different source recordings.

| Cue | Takes | Sources (pack: files) |
| --- | --- | --- |
| `tackle_light` | 3 | kenney: impactPunch_medium_000.ogg, impactPunch_medium_001.ogg, impactPunch_medium_002.ogg, impactSoft_medium_000.ogg, impactSoft_medium_001.ogg, impactSoft_medium_002.ogg; wyzowl: foley-fabric-touch.wav |
| `block_hit` | 3 | kenney: impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg, impactSoft_medium_001.ogg, impactSoft_medium_002.ogg, impactSoft_medium_003.ogg; wyzowl: foley-plastic-touch.wav |
| `tackle` | 3 | bfh: bfh1_hit_04.ogg, bfh1_hit_08.ogg, bfh1_hit_13.ogg; kenney: impactPunch_heavy_000.ogg, impactPunch_heavy_001.ogg, impactPunch_heavy_002.ogg, impactSoft_heavy_000.ogg, impactSoft_heavy_001.ogg, impactSoft_heavy_002.ogg; warfork: dash_1.ogg, pain50.ogg, pain75.ogg |
| `big_hit` | 3 | bfh: bfh1_breaking_02.ogg, bfh1_hit_05.ogg, bfh1_hit_06.ogg, bfh1_hit_09.ogg, bfh1_hit_10.ogg, bfh1_hit_12.ogg; kenney: impactPunch_heavy_001.ogg, impactPunch_heavy_002.ogg, impactPunch_heavy_003.ogg, impactSoft_heavy_002.ogg, impactSoft_heavy_003.ogg, impactSoft_heavy_004.ogg; warfork: pain100.ogg, pain75.ogg, pain50.ogg; wyzowl: impact-deep-hard.wav |
| `big_hit_monster` | 3 | bfh: bfh1_breaking_01.ogg, bfh1_breaking_02.ogg, bfh1_hit_01.ogg, bfh1_hit_03.ogg, bfh1_hit_11.ogg, bfh1_rock_breaking_02.ogg; kenney: impactPunch_heavy_000.ogg, impactPunch_heavy_001.ogg, impactPunch_heavy_002.ogg, impactPunch_heavy_003.ogg, impactPunch_heavy_004.ogg, impactSoft_heavy_000.ogg, impactSoft_heavy_001.ogg, impactSoft_heavy_002.ogg; warfork: death.ogg, pain100.ogg, pain100.ogg; wyzowl: boom-hit-strong.wav, cinematic-slam-big.wav |
| `hit_thud` | 1 | wyzowl: impact-deep-hard.wav |
| `truck` | 3 | bfh: bfh1_hit_04.ogg, bfh1_hit_07.ogg, bfh1_hit_08.ogg; kenney: impactPunch_heavy_000.ogg, impactPunch_heavy_001.ogg, impactPunch_heavy_004.ogg, impactSoft_heavy_000.ogg, impactSoft_heavy_003.ogg, impactSoft_heavy_004.ogg; warfork: dash_1.ogg, dash_2.ogg, jump_2.ogg; woosh: Classic Swish 1.wav, Thunk 1.wav, Thunk 2.wav |
| `stiff_arm` | 3 | kenney: impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg, impactSoft_medium_000.ogg, impactSoft_medium_001.ogg, impactSoft_medium_004.ogg; warfork: jump_1.ogg, jump_2.ogg, wj_1.ogg; wyzowl: swish-hard.wav, swish-medium.wav, whoosh-fast-hard.wav |
| `wall_hit` | 3 | karoryfer: chain_drop.wav; kenney: footstep_concrete_001.ogg, footstep_concrete_002.ogg, footstep_concrete_003.ogg, impactPunch_heavy_000.ogg, impactPunch_heavy_001.ogg, impactPunch_heavy_002.ogg, impactSoft_heavy_000.ogg, impactSoft_heavy_001.ogg, impactSoft_heavy_002.ogg; wyzowl: impact-deep-hard.wav |
| `footstep_turf` | 4 | kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg, impactSoft_medium_000.ogg, impactSoft_medium_001.ogg, impactSoft_medium_002.ogg, impactSoft_medium_003.ogg |
| `land_turf` | 3 | kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg, impactSoft_medium_002.ogg, impactSoft_medium_003.ogg, impactSoft_medium_004.ogg; wyzowl: foley-fabric-touch.wav |
| `jump` | 3 | kenney: footstep_grass_002.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg; warfork: jump_1.ogg, jump_2.ogg, wj_2.ogg; wyzowl: swish-medium.wav, zip-out-hard.wav, zip-out-medium.wav |
| `stumble` | 3 | kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg, impactPunch_medium_000.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg; wyzowl: foley-fabric-slide.wav |
| `tackle_whiff` | 3 | kenney: footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg; warfork: dash_1.ogg, dash_2.ogg, jump_2.ogg; woosh: Classic Swish 2.wav, Swish 1.wav, Swish 4.wav; wyzowl: swish-hard.wav, whoosh-fast-hard.wav, whoosh-fast-medium.wav |
| `dive` | 3 | kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, impactSoft_heavy_001.ogg, impactSoft_heavy_002.ogg, impactSoft_heavy_003.ogg; warfork: dash_1.ogg, dash_2.ogg, jump_1.ogg; wyzowl: foley-fabric-slide.wav, whoosh-fast-hard.wav, whoosh-medium-hard.wav, whoosh-medium-medium.wav |
| `juke` | 3 | kenney: footstep_grass_002.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg; wyzowl: swish-hard.wav, swish-medium.wav, zip-out-hard.wav |
| `spin` | 3 | woosh: Twirl Smol 3.wav, Twirl Smol 4.wav, Twirl Smol 5.wav; wyzowl: whoosh-fast-hard.wav |
| `hurdle` | 3 | kenney: footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg; warfork: jump_1.ogg, jump_2.ogg, wj_1.ogg; wyzowl: zip-in-hard.wav, zip-in-medium.wav, whoosh-medium-hard.wav |
| `move_beat` | 3 | kenney: impactPunch_medium_001.ogg, impactPunch_medium_002.ogg, impactPunch_medium_003.ogg; wyzowl: swish-hard.wav, zip-out-hard.wav |
| `ankle_break` | 3 | bfh: bfh1_breaking_02.ogg, bfh1_breaking_03.ogg, bfh1_wood_breaking_02.ogg; kenney: footstep_grass_000.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg, impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg, impactSoft_heavy_002.ogg, impactSoft_heavy_003.ogg, impactSoft_heavy_004.ogg; wyzowl: swish-hard.wav |
| `snap` | 3 | kenney: impactPunch_medium_000.ogg, impactPunch_medium_001.ogg, impactPunch_medium_002.ogg, impactSoft_medium_001.ogg, impactSoft_medium_002.ogg, impactSoft_medium_003.ogg; wyzowl: foley-fabric-touch.wav |
| `throw` | 3 | kenney: impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg; woosh: Twirl Smol 1.wav, Twirl Smol 2.wav, Twirl Smol 6.wav; wyzowl: whoosh-fast-hard.wav, whoosh-fast-medium.wav, whoosh-medium-hard.wav |
| `catch` | 3 | kenney: impactPunch_medium_001.ogg, impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactSoft_medium_000.ogg, impactSoft_medium_003.ogg, impactSoft_medium_004.ogg; wyzowl: foley-fabric-touch.wav |
| `swat` | 3 | kenney: impactPunch_medium_002.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg; wyzowl: swish-hard.wav |
| `fumble` | 3 | karoryfer: tom_RMIF_22.wav, tom_Szpaderski_14.wav, tom_Szpaderski_15.wav; kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg, impactPunch_medium_000.ogg, impactPunch_medium_001.ogg, impactPunch_medium_002.ogg; wyzowl: foley-fabric-slide.wav |
| `incomplete` | 3 | karoryfer: tom_RMIF_22.wav, tom_Szpaderski_14.wav, tom_Szpaderski_15.wav; kenney: footstep_grass_000.ogg, footstep_grass_001.ogg, footstep_grass_002.ogg, footstep_grass_003.ogg, footstep_grass_004.ogg |
| `lateral` | 3 | kenney: impactPunch_medium_000.ogg, impactPunch_medium_003.ogg, impactPunch_medium_004.ogg; wyzowl: swish-hard.wav, swish-medium.wav, zip-out-medium.wav |
| `wall_touch` | 3 | kenney: footstep_concrete_000.ogg, footstep_concrete_001.ogg, footstep_concrete_002.ogg, impactSoft_medium_002.ogg, impactSoft_medium_003.ogg, impactSoft_medium_004.ogg |
| `wall_jump` | 3 | kenney: footstep_concrete_001.ogg, footstep_concrete_002.ogg, footstep_concrete_003.ogg, impactSoft_medium_000.ogg, impactSoft_medium_003.ogg, impactSoft_medium_004.ogg; warfork: jump_1.ogg, wj_1.ogg, wj_2.ogg; wyzowl: swish-hard.wav, zip-out-hard.wav, whoosh-fast-hard.wav |
| `fence_bounce` | 3 | karoryfer: chain_drop.wav; kenney: impactSoft_medium_000.ogg, impactSoft_medium_001.ogg, impactSoft_medium_002.ogg |
| `yeet_mode_loop` | 1 | synthesis only |
| `yeet_cash_in` | 1 | kenney: impactPunch_heavy_000.ogg; wyzowl: boom-hit-strong.wav |
| `score_sting` | 1 | karoryfer: crash_UD_16.wav, kick_marching_20_old.wav, snare_16x7.wav |

## Kept from #250 (not rebuilt here)

`whistle` and `whistle_score` (ElevenLabs, see `sound-pack-250.md`), the crowd cues, `bark_taunt`, `bark_celebrate` and the UI cues keep their #250 files and levels.
