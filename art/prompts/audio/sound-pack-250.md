# Sound pack, issue #250 (Tim's chosen sounds)

- **Date:** 2026-12-15 (pack assembled and imported)
- **Tool:** a mix, see the per-file table: recorded CC0 foley, the project's own scripted synthesis, one ElevenLabs Sound Effects v3 generation (whistles), and **sounds Tim made with an AI audio generator** (Stable Audio 3 small-sfx, prompts logged below)
- **Used in:** `assets/audio/sfx/` (replaces the catalog cues of `data/audio/sfx_catalog.tres`) and `assets/audio/sfx/unwired/` (staged, no cue yet)
- **Licence note:** see the source key and the table. Nothing is final: this is Tim's audition set, and every rights-review item must be cleared before a release build. Not imported: the music tracks, the three announcer clips (CC BY 4.0, would need an in-game credit) and `crowd_stomp_clap` (dropped).

## Steam AI disclosure items

- The ElevenLabs whistle (`whistle.wav` and the five `whistle_*` edits of it). Tool: ElevenLabs Sound Effects v3, generated 2026-12-11. Prompt: "Two rapid, authoritative blasts from an American football referee's pealess whistle, the first short and clipped followed immediately by a longer sharp blast. Crisp close-range recording outdoors in a stadium, dry and isolated with no crowd, commentary, or music." Plan (per Tim): ElevenLabs' cheapest paid plan. ElevenLabs states paid plans include a commercial licence for sound effects and the free plan is non-commercial; the rule against reselling the effects as isolated samples does not affect shipping them inside a game. Tim says it was the cheap paid plan.
- The generator-made files, 20 from the pack plus the 4 street crowd cues below (prompts below): `ankle_break`, `bark_celebrate`, `bark_hit`, `bark_taunt`, `big_hit`, `big_hit_monster`, `block_hit`, `crowd_bed`, `dive_land`, `fumble`, `hit_thud`, `jump`, `move_beat`, `stiff_arm`, `stumble`, `swat`, `tackle`, `tackle_whiff`, `wall_hit`, `yeet_mode_loop`. Tool (per Tim, 2026-12-16): Stable Audio 3 `small-sfx`, the portable TFLite build run locally on CPU. Licence: the Hugging Face model card lists the Stability AI Community License (https://stability.ai/license); per Stability's terms, free commercial use and ownership of outputs for organisations under US$1M annual revenue, an Enterprise License above that. Prompts are logged in the section below (taken from Tim's sound list); seeds were not recorded.

## Prompts for the 20 generator-made files

Per Tim (2026-12-16): each file was made with Stable Audio 3 small-sfx using the prompt for that name in his sound list (`sound-listupdate.md`, version of 2026-12-15 18:36, section "Prompts"), unchanged. Seeds and other generation settings were not recorded. The prompts below are copied from that document, not from the generator's own history.

- `ankle_break`: A cartoonish ankle-breaking juke: a quick shoe squeak, a snappy rubbery twist and a short crunchy pop, funny and exaggerated. Dry and isolated, no music, no voices, no background noise.
- `bark_celebrate`: A short triumphant open-throat roar or yell from a male athlete, vowel-only 'RAAAH', close-mic, raw and dry, about 0.7 seconds. No words, no 'yeah', no speech.
- `bark_hit`: A very short grunt of effort and impact from a male athlete: a quick breathy 'hnh' or 'huh', close-mic, raw and dry, under 0.4 seconds. Only a breath and a grunt, no words, no 'ow' or 'oof', no screaming.
- `bark_taunt`: A very short cocky breathy 'heh' or huff-laugh from a male athlete, close-mic, raw and dry, under 0.6 seconds. Attitude only, no words, no phrases, no evil laugh.
- `big_hit`: A massive football collision: a loud explosive pad crunch with a deep sub-bass boom and a quick rattle tail, exaggerated and cinematic, arcade-style impact. Dry and isolated, no music, no voices, no background noise.
- `big_hit_monster`: An over-the-top, giant football hit: a huge bone-shaking impact with a thunderous low boom, crunching armour-like pad layers, a metallic ring and a slow rumbling decay. Exaggerated arcade hit, very powerful. Dry and isolated, no music, no voices, no background noise.
- `block_hit`: A very short football lineman block: a soft padded thump of two shoulder pads colliding, tight and dry. Dry and isolated, no music, no voices, no background noise.
- `crowd_bed`: A seamless looping outdoor street ambience at a city playground: a quiet murmur of a few people talking, distant traffic hush, soft wind, a couple of birds, a faint far-off boombox thump and an occasional chain-link rattle. Steady level, no clear words, no stadium, no big crowd, no music melody.
- `dive_land`: A football player belly-sliding onto grass after a dive: a heavy body thud and a long turf slide scrape. Dry and isolated, no music, no voices, no background noise.
- `fumble`: A football being slapped out of a runner's arms: one bright, sharp leather slap, a quick cloth scramble, then two hollow football bounces on grass, the second quieter. Close-range, crisp, no low boom. Dry and isolated, no door sounds, no wood thumps, no music, no voices, no background noise.
- `hit_thud`: A deep sub-bass impact thud, a single low drum-like hit with a fast attack and short rumbling tail, no mids, no top end. Clean and dry.
- `jump`: A short cleat push-off from turf for a jump, a light snappy launch with a tiny cloth swish. Dry and isolated, no music, no voices, no background noise.
- `move_beat`: A fast punchy swoosh with a snappy whip-crack accent, like a player slipping past a defender, bright and satisfying. Dry and isolated, no music, no voices, no background noise.
- `stiff_arm`: A football stiff-arm: a quick arm swish and a hard smack of a palm against shoulder pads, snappy and aggressive. Dry and isolated, no music, no voices, no background noise.
- `stumble`: A football player stumbling mid-run: scuffing cleats on turf, a quick off-balance shuffle and a small pad bump, short and snappy. Dry and isolated, no music, no voices, no background noise.
- `swat`: A flat palm slapping a leather football in mid-air: one short, bright leather smack with a tiny air swish just before it, under 0.3 seconds, no low end. Dry and isolated, no door sounds, no wood knocks, no drums, no music, no voices, no background noise.
- `tackle`: A solid football tackle: a heavy shoulder-pad thud, a crunch of plastic and foam, and a body hitting turf with a short grunt-free thump. Punchy and close. Dry and isolated, no music, no voices, no background noise.
- `tackle_whiff`: A football defender lunging and missing: a fast cloth swish of an arm grabbing at air with a short sliding turf scuff, light and quick. Dry and isolated, no music, no voices, no background noise.
- `wall_hit`: A heavy body hitting a concrete wall, then a chain-link fence shaking: a dull wide concrete thud with a low boom underneath, followed 30 milliseconds later by a noisy chain-link and thin sheet-metal rattle that fades over half a second. Dull and noisy, no clear pitch or ringing tone. Dry and isolated, no pots or pans, no bells, no anvil, no music, no voices, no background noise.
- `yeet_mode_loop`: A seamless loop of a big fire: a steady bonfire crackle with a low roaring gas-flame whoosh underneath and a faint slow low pulse, with occasional small ember pops. Warm, hot and tense, powerful but quiet enough to sit under a match. Fire only, no electric hum, no sci-fi drone, no music, no voices.

## Street crowd (replaces the archive recordings)

On 2026-12-16 Tim approved swapping the Internet Archive crowd recordings for street-style ones (small group, outdoors; his updated list dropped the stadium crowd). True CC0 recordings of this kind were not found on OpenGameArt (only an "ooh" and a giggle), so the four were generated locally with Stable Audio 3 small-sfx (TFLite, CPU, w8a8, SAME-S decoder), seed 1 of 3, using the list's prompts. Other seeds are in Tim's `4NY-game-sounds/crowd-street-candidates/` for auditioning. Same licence and disclosure as the other generated files. Nobody has listened to these yet. The old archive recordings are no longer in the repo, so the rights-review item below no longer applies to shipped files.

- `crowd_cheer`: A small group of five friends cheering outdoors at a playground: two or three scattered whoops, a few hand claps and a short laugh, close and dry with no echo. Wordless, no chant, no stadium roar, no music.
- `crowd_boo`: A few friends groaning and razzing outdoors at a bad play: two or three low 'awww' groans and one short playful boo, close and dry with no echo. No readable words, no stadium crowd, no music.
- `crowd_roar_td`: Six to eight friends erupting in celebration outdoors at a street football game: overlapping whoops and yells, hand claps and foot stomps on pavement, with one short air horn blast, close and rough with no echo. Wordless, no chant, no stadium roar, no music.
- `crowd_groan`: Three friends' disappointed 'awww' groan outdoors after a missed chance, short and falling in pitch, close and dry with no echo. No words, no stadium crowd, no music.

## Rights-review item (resolved: archive recordings removed)

The crowd recordings (`crowd_boo`, `crowd_cheer`, `crowd_groan`, `crowd_roar_td`) come from the Internet Archive item "Red Library: Crowds Indoor 2", which labels them CC0. The archive says they are digitized USC Cinema / Sunset Editorial sound effects, and the preservation account (https://blog.freesound.org/?p=1515) says that collection was partly built from copied freelancers' collections. The CC0 label is the archive's claim; chain of title is not verified.

## Source key

- `tiny`: Vehicle, “Fantasy Sound Effects (Tinysized SFX),” CC0 as labelled by creator: https://opengameart.org/content/fantasy-sound-effects-tinysized-sfx ; archive https://opengameart.org/sites/default/files/tinysized.zip . Recording, not AI-generated.
- `rubber`: rubberduck, “100 CC0 SFX #2,” CC0 as listed: https://opengameart.org/content/100-cc0-sfx-2 ; archive https://opengameart.org/sites/default/files/sfx_100_v2.zip .
- `human`: rubberduck, “80 CC0 creture SFX #2,” https://opengameart.org/content/80-cc0-creture-sfx-2 . Source labels this creator-made pack CC0, and the user approved use for hit grunts. Individual human_*.ogg files are tagged human, but their delivery and independent takes are unverified pending listening.
- `project`: existing project asset in `assets/audio/sfx/`, programmatic DSP, described by `assets/audio/sfx/README.md` and per-cue `art/prompts/audio/` as original work dedicated CC0. Not AI-generated.
- `new`: original deterministic DSP generated in `_sources/build_candidates.py`; no samples or AI model.
- `user`: user-supplied ElevenLabs Sound Effects v3 whistle MP3, generated 2026-12-11 per supplied file/list. The plan, account, prompt text, and resulting commercial-use rights are not established here; no CC0 claim. Prompt documented elsewhere per user.
- `usc`: Internet Archive, “Red Library: Crowds Indoor 2,” https://archive.org/details/Red_Library_Crowds_Indoor_2 ; source claims CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/ . Archive describes these as digitized USC Cinema and/or Sunset Editorial sound effects; underlying chain of title has not been independently verified. The preservation account https://blog.freesound.org/?p=1515 describes a historical collection built in part from copied freelance editors’ sound collections: hold for rights review before release.


All sources above are listed as the pack's `SOURCE-MANIFEST.md` states them (assertions by the source pages, not independently verified). The pack's build scripts and source downloads stay on Tim's machine; they are not in the repo.

## Imported files

Edits listed are the ones `tools/audio/import_sound_pack.py` applied on import (the pack's own edits, such as layering and trimming, are in the pack manifest). The pack files were 44.1 kHz; no resampling was done, so the files are 44.1 kHz mono 16-bit. The hash is the first 12 hex digits of the SHA-256 of the file in the repo.

| File (in `assets/audio/sfx/`) | Source | Import edit | Length | SHA-256 |
| --- | --- | --- | --- | --- |
| `ankle_break.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:juke.wav`, `tiny:wood-twigs-break-01.wav`) | stereo to mono | 1.0 s | `028ded0fe1b0` |
| `audible_chime.wav` | `project:audible_chime.wav` | none | 0.3 s | `4da4ea89c595` |
| `unwired/ball_bounce.wav` | `project:incomplete.wav`, `tiny:quiver-leather-squeeze-01.wav` | none | 0.24 s | `f21fc4b59681` |
| `unwired/ball_bounce_2.wav` | `project:incomplete.wav`, `tiny:quiver-leather-squeeze-01.wav` | none | 0.24 s | `edae8e548de8` |
| `unwired/ball_recover.wav` | `tiny:quiver-leather-squeeze-01.wav`, `tiny:cloth-pouch-shake-02.wav` | none | 0.3 s | `532609859ec4` |
| `unwired/bank_bounce.wav` | `project:catch.wav`, `tiny:metal-hammer-hit-02.wav`, `tiny:tube-plastic-whoosh-01.wav` | none | 0.4 s | `0c9479c64c11` |
| `bark_celebrate.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version | stereo to mono, scaled x0.766 | 1.0 s | `057f5a9e1530` |
| `unwired/bark_hit.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `human:human_01.ogg`) | stereo to mono, scaled x0.795 | 1.0 s | `ba181fc263b8` |
| `unwired/bark_hit_2.wav` | `human:human_02.ogg` | none | 0.482 s | `c9f7e95b73c9` |
| `unwired/bark_hit_3.wav` | `human:human_03.ogg` | none | 0.482 s | `29fa261e29b1` |
| `unwired/bark_hit_4.wav` | `human:human_04.ogg` | none | 0.482 s | `6a730894cf0f` |
| `bark_taunt.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version | stereo to mono | 1.0 s | `148ece39c3e1` |
| `big_hit.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:big_hit.wav`, `tiny:wood-twigs-break-01.wav`) | stereo to mono, scaled x0.512 | 1.0 s | `ff4e72ed75fa` |
| `unwired/big_hit_2.wav` | `project:big_hit.wav`, `tiny:wood-twigs-break-01.wav` | none | 0.7 s | `2b5de9ec6c36` |
| `big_hit_monster.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:big_hit_monster.wav`, `rubber:sfx100v2_thunder_01.ogg`) | stereo to mono, scaled x0.6 | 1.0 s | `f1f24b292107` |
| `block_hit.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:block_hit.wav`, `tiny:cloth-pouch-shake-01.wav`) | stereo to mono, trimmed to 0.97 s, 30 ms fade, scaled x0.89 | 0.97 s | `7f0a1d396d0f` |
| `unwired/block_hit_2.wav` | `project:block_hit.wav`, `tiny:cloth-pouch-shake-01.wav` | none | 0.16 s | `f4a87e725576` |
| `catch.wav` | `project:catch.wav`, `tiny:quiver-leather-squeeze-01.wav` | none | 0.24 s | `fe90a5c50d9a` |
| `crowd_bed.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `usc:R07-04-Large Crowd in Closed Space.flac`) | stereo to mono | 30.0 s | `c06800d6f10f` |
| `crowd_boo.wav` | **GENERATED by Tim's tool (Stable Audio 3 small-sfx, TFLite CPU), seed 1, Stability AI Community License**; prompt in the street-crowd section below | stereo to mono, scaled x0.512 | 1.8 s | `cebc8d31bc0c` |
| `crowd_cheer.wav` | **GENERATED by Tim's tool (Stable Audio 3 small-sfx, TFLite CPU), seed 1, Stability AI Community License**; prompt in the street-crowd section below | stereo to mono | 2.0 s | `8e10963619e9` |
| `unwired/crowd_groan.wav` | `usc:R07-20-Chorus of Boos.flac` | none | 1.1 s | `57fc7e8a4772` |
| `crowd_roar_td.wav` | **GENERATED by Tim's tool (Stable Audio 3 small-sfx, TFLite CPU), seed 1, Stability AI Community License**; prompt in the street-crowd section below | stereo to mono | 3.0 s | `6ca5b34db4c6` |
| `dive.wav` | `project:dive.wav`, `tiny:tube-plastic-whoosh-02.wav` | scaled x0.667 | 0.5 s | `e00032efb932` |
| `unwired/dive_land.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:land_turf.wav`, `tiny:soil-steps-01.wav`) | stereo to mono, scaled x0.767 | 1.0 s | `73a3309a2640` |
| `fence_bounce.wav` | `project:fence_bounce.wav`, `tiny:metal-fork-scrape-01.wav` | scaled x0.667 | 0.7 s | `6c78171ca06d` |
| `footstep_turf.wav` | `project:footstep_turf.wav`, `tiny:soil-steps-01.wav` | none | 0.14 s | `6d5a1acf005f` |
| `unwired/footstep_turf_2.wav` | `tiny:soil-steps-01.wav`, `project:footstep_turf.wav` | none | 0.14 s | `fdc554345c83` |
| `unwired/footstep_turf_3.wav` | `tiny:boots-leather-step-01.wav`, `project:footstep_turf.wav` | none | 0.14 s | `013beffebf4f` |
| `unwired/footstep_turf_4.wav` | `tiny:mud-steps-03.wav`, `project:footstep_turf.wav` | none | 0.14 s | `9c975ecc19a6` |
| `fumble.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:fumble.wav`, `tiny:quiver-leather-squeeze-01.wav`) | stereo to mono, trimmed to 0.97 s, 30 ms fade, scaled x0.824 | 0.97 s | `b46b9d4c86c6` |
| `hit_thud.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:hit_thud.wav`) | stereo to mono, scaled x0.512 | 1.0 s | `859c201519a5` |
| `hurdle.wav` | `project:hurdle.wav`, `tiny:tube-plastic-whoosh-01.wav` | scaled x0.667 | 0.32 s | `7e63d9b08155` |
| `incomplete.wav` | `project:incomplete.wav`, `tiny:quiver-leather-squeeze-01.wav` | scaled x0.667 | 0.33 s | `48665fcb4b6f` |
| `juke.wav` | `project:juke.wav`, `tiny:tube-plastic-whoosh-02.wav` | scaled x0.667 | 0.2 s | `1388c01bbfa9` |
| `jump.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:land_turf.wav`, `tiny:tube-plastic-whoosh-01.wav`) | stereo to mono | 1.0 s | `bd1e23033e0d` |
| `land_turf.wav` | `project:land_turf.wav`, `tiny:soil-steps-01.wav` | none | 0.25 s | `0ceb340e7f0d` |
| `lateral.wav` | `project:lateral.wav`, `tiny:tube-plastic-whoosh-02.wav` | scaled x0.667 | 0.25 s | `fd6040c20dd2` |
| `move_beat.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `tiny:tube-plastic-whoosh-02.wav`, `project:move_beat.wav`) | stereo to mono, trimmed to 0.97 s, 30 ms fade, scaled x0.773 | 0.97 s | `4f639aba1529` |
| `play_clock_tick.wav` | `project:play_clock_tick.wav` | none | 0.08 s | `b61e7209d95e` |
| `unwired/pump_fake.wav` | `project:throw.wav`, `tiny:tube-plastic-whoosh-01.wav` | none | 0.22 s | `49efee018a4c` |
| `score_sting.wav` | `project:score_sting.wav` | none | 1.2 s | `3374709fdf61` |
| `snap.wav` | `project:snap.wav`, `tiny:quiver-leather-squeeze-01.wav` | none | 0.23 s | `705289272b00` |
| `spin.wav` | `project:spin.wav`, `tiny:cloth-pouch-shake-01.wav` | scaled x0.667 | 0.32 s | `3d01265ae426` |
| `unwired/stadium_horn.wav` | `project:score_sting.wav` | none | 1.1 s | `5dcb10897b62` |
| `stiff_arm.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:tackle_light.wav`, `tiny:tube-plastic-whoosh-01.wav`) | stereo to mono, scaled x0.779 | 1.0 s | `dfd66a7a43f9` |
| `stumble.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:stumble.wav`, `tiny:soil-steps-01.wav`) | stereo to mono | 1.0 s | `af1896727c77` |
| `unwired/style_pass.wav` | `project:audible_chime.wav`, `project:move_beat.wav` | none | 0.55 s | `09b8a8bb040c` |
| `swat.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:catch.wav`, `tiny:quiver-leather-squeeze-01.wav`) | stereo to mono | 1.0 s | `6c5f53d7b1b4` |
| `tackle.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:tackle.wav`, `tiny:cloth-pouch-shake-02.wav`) | stereo to mono | 1.0 s | `c7d4fcdab63a` |
| `unwired/tackle_2.wav` | `project:tackle.wav`, `tiny:cloth-pouch-shake-02.wav` | none | 0.46 s | `e9eb59b57c51` |
| `tackle_light.wav` | `project:tackle_light.wav`, `tiny:cloth-pouch-shake-01.wav` | none | 0.35 s | `0eaceadf2f0e` |
| `unwired/tackle_light_2.wav` | `project:tackle_light.wav`, `tiny:cloth-pouch-shake-01.wav` | none | 0.35 s | `fd12b3ffbc3b` |
| `tackle_whiff.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `tiny:tube-plastic-whoosh-01.wav`, `project:tackle_whiff.wav`) | stereo to mono | 1.0 s | `ff73ec2c12c5` |
| `throw.wav` | `project:throw.wav`, `tiny:tube-plastic-whoosh-01.wav` | none | 0.4 s | `9ab16c734e0b` |
| `unwired/throw_lob.wav` | `project:throw.wav`, `tiny:tube-plastic-whoosh-02.wav` | none | 0.6 s | `ceb837ac2709` |
| `truck.wav` | `project:big_hit.wav`, `tiny:wood-twigs-break-01.wav` | none | 0.6 s | `b5d30bdad483` |
| `unwired/turbo.wav` | `project:turbo.wav`, `tiny:tube-plastic-whoosh-01.wav` | none | 0.55 s | `9aa445e31772` |
| `unwired/ui_banner.wav` | `project:ui_confirm.wav`, `tiny:metal-hammer-hit-01.wav`, `tiny:compressed-air-spray-01.wav` | none | 0.7 s | `e6e1d6a452b5` |
| `unwired/ui_error.wav` | `project:ui_cancel.wav`, `tiny:paralyzer-discharge-01.wav` | none | 0.25 s | `d540a8c82d9b` |
| `unwired/ui_lose_sting.wav` | `project:score_sting.wav`, `project:ui_cancel.wav` | none | 1.8 s | `4b6e6149546c` |
| `unwired/ui_slider.wav` | `project:ui_focus.wav` | none | 0.065 s | `209bb3c56321` |
| `unwired/ui_stat_tick.wav` | `project:play_clock_tick.wav` | none | 0.08 s | `b61e7209d95e` |
| `unwired/ui_tab.wav` | `tiny:metal-fork-scrape-01.wav`, `project:ui_focus.wav` | none | 0.15 s | `084901b5cafe` |
| `unwired/ui_transition.wav` | `tiny:metal-knife-scrape-01.wav`, `project:ui_confirm.wav` | none | 0.7 s | `69c3b596d20b` |
| `unwired/ui_win_sting.wav` | `project:score_sting.wav`, `tiny:metal-hammer-hit-02.wav` | none | 1.8 s | `b295b86a7154` |
| `unwired/wall_catch.wav` | `project:catch.wav`, `tiny:metal-hammer-hit-02.wav` | none | 0.42 s | `127a91f48ad8` |
| `unwired/wall_catch_land.wav` | `project:land_turf.wav`, `tiny:metal-hammer-hit-02.wav` | none | 0.3 s | `c37fdb6618c8` |
| `wall_hit.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `project:wall_hit.wav`, `tiny:metal-hammer-hit-01.wav`) | stereo to mono | 1.0 s | `2ee6718a9a85` |
| `wall_jump.wav` | `project:wall_jump.wav`, `tiny:metal-hammer-hit-02.wav` | scaled x0.667 | 0.3 s | `969a933f4b53` |
| `unwired/wall_run_loop.wav` | `tiny:metal-fork-scrape-01.wav` | none | 2.0 s | `3ff045da9aea` |
| `wall_touch.wav` | `project:wall_touch.wav`, `tiny:metal-hammer-hit-02.wav` | none | 0.16 s | `27bb6ea27ff3` |
| `whistle.wav` | `user:whistle-elevenlabs-original.mp3` | none | 0.96 s | `92a610922140` |
| `unwired/whistle_incomplete.wav` | `user:whistle-elevenlabs-original.mp3` | none | 0.3 s | `84ceec28c5ec` |
| `unwired/whistle_period_end.wav` | `user:whistle-elevenlabs-original.mp3` | none | 1.33 s | `621a5075346f` |
| `unwired/whistle_ready.wav` | `user:whistle-elevenlabs-original.mp3` | none | 0.25 s | `229e10b13c88` |
| `whistle_score.wav` | `user:whistle-elevenlabs-original.mp3` | none | 0.9 s | `48dcd6cc8dd3` |
| `unwired/whistle_timeout.wav` | `user:whistle-elevenlabs-original.mp3` | none | 0.59 s | `5eb0dde4fe31` |
| `unwired/yeet_award.wav` | `project:ui_focus.wav`, `project:audible_chime.wav` | none | 0.15 s | `4b0e8ba9704d` |
| `unwired/yeet_break.wav` | `project:big_hit.wav`, `project:fence_bounce.wav` | none | 0.55 s | `6f09a0c5d537` |
| `yeet_cash_in.wav` | `project:yeet_cash_in.wav`, `tiny:metal-hammer-hit-01.wav` | none | 1.2 s | `a12239065ba1` |
| `unwired/yeet_clash.wav` | `project:yeet_cash_in.wav`, `project:big_hit_monster.wav`, `tiny:paralyzer-discharge-01.wav` | none | 1.25 s | `3f7ed56de6de` |
| `unwired/yeet_end.wav` | `tiny:paralyzer-discharge-01.wav`, `project:ui_cancel.wav` | none | 0.8 s | `195a70e89574` |
| `unwired/yeet_mode_loop.wav` | **GENERATED by Tim with Stable Audio 3 small-sfx (SA3, TFLite, local CPU build), Stability AI Community License; prompts in the section below**. Replaces the earlier pack version (that version: `new:60 Hz harmonic hum, 2 Hz periodic amplitude modulation`) | stereo to mono, scaled x0.512 | 8.0 s | `af4fde52cc94` |
| `unwired/yeet_ready.wav` | `project:audible_chime.wav`, `tiny:paralyzer-discharge-01.wav` | none | 0.65 s | `e46607316fd3` |

## Kept from main, not replaced

`crowd_gasp` keeps the original synthesized placeholder: Tim rejected the pack's gasp (2026-12-16) and will find a replacement himself.

`ui_focus`, `ui_confirm` and `ui_cancel` keep the Molten Steel metal sounds from #794 / #806. The pack carried the older synthesized versions of those three.
