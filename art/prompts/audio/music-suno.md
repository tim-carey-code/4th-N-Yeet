# Music: main menu, in-match loop and victory song (Suno)

- **Date:** 2026-12-16 (Tim sent the files in the project thread)
- **Tool:** Suno (AI music generator), run by Tim. **Steam AI disclosure item.**
- **Suno plan:** paid plan ($10/month, bought 2026-12-15), per the coordinator; songs made on a paid plan are owned by the subscriber. To confirm by Tim.
- **Prompts (to confirm by Tim; these are the prompts the coordinator gave him, he may have tweaked them):**
  - Menu song, style: "gritty street hip hop anthem, hard boom bap drums, punchy 808s, brass stabs, record scratches, aggressive confident male rap, crowd chants, 95 bpm". Lyrics start "Concrete field and a chain-link fence", hook "Fourth and Yeet, we don't punt".
  - In-game loop, style: "gritty street hip hop instrumental, hard boom bap drums, punchy 808s, brass stabs, record scratches, dark piano loop, raw and grimy, 95 bpm, loopable, no vocals".
- **Suno version/model:** not recorded.
- **Used in:** `assets/audio/music/main_menu.ogg` (main menu, "4th N Yeet", 106 s, longer version sent 2026-12-16 02:05 UTC, replaced the 43 s first cut) and `assets/audio/music/in_game_loop.ogg` (matches, "in game loop", 66 s, instrumental). Played by `MusicLoop` on the Music bus, looped.
- **Source files:** Tim's WAVs (48 kHz stereo), converted with `ffmpeg -c:a libvorbis -q:a 6` to keep the repo small. Imported with loop on.
- **Open:** the loop points are the file ends; if either song has an audible gap or click on repeat, Tim should say so and we will trim or crossfade. The in-match level (`MATCH_SONG_DB`, -6 dB) is a guess.

## Victory song, "Run It Back"

- **Used in:** `assets/audio/music/run_it_back.ogg` (31 s, plays once on the end-of-game screen when the human's team wins; the in-match loop fades out first).
- **Style prompt (to confirm by Tim; the one the coordinator gave him):** "gritty street hip hop, hard boom bap drums, punchy 808s, triumphant brass stabs, record scratches, confident cocky male rap, crowd chants, block party energy, 93 bpm".

## Match soundtrack

The in-match loop is track 1 of a shuffled playlist (`data/audio/match_playlist.tres`). Every Suno song added to it needs its own entry here (date, style prompt, lyrics source, plan) for the Steam AI disclosure.

Songs in the playlist (Suno, Tim's paid plan; prompts are what the coordinator gave Tim, **to confirm by Tim**). Shared style: "gritty street hip hop, hard boom bap drums, punchy 808s, brass stabs, record scratches, aggressive raw male rap, crowd chants".
- `in_game_loop.ogg`, "In Game Loop": see above.
- `chain_link.ogg`, "Chain Link" (101 s): shared style, 92 bpm.
- `no_pads.ogg`, "No Pads" (90 s): shared style, 98 bpm, plus "menacing piano, dark".
- `blacktop_legend.ogg`, "Blacktop Legend" (132 s): shared style, 88 bpm, plus "soulful sample, triumphant horns".
Lyrics were not recorded.

## Prompt Mob songs (album "Sold Out Futures"), added 2026-12-16

- **Date:** 2026-12-16 (Tim sent the mastered WAVs in the project thread)
- **Tool:** Suno (Tim's paid plan), written by Tim + Claude as the band "Prompt Mob". **Steam AI disclosure item.** Songs are tracks on the album "Sold Out Futures" (lyrics and style prompts live in the album doc `music/prompt-mob/sold-out-futures.md` in the project files).
- **Songs:** `out_of_network.ogg` "Out of Network" (226 s), `screen_time.ogg` "Screen Time" (242 s), `take_two.ogg` "Take Two" (230 s). Style prompts and lyrics for these three were not recorded here, **to confirm by Tim**.
- **Loudness:** masters are about -10 LUFS integrated; the older songs are about -16. Each new row in `match_playlist.tres` has `gain_db = -6.0` so they sit at the same level. Measured with ffmpeg `ebur128`; the ear check is Tim's.
- **Explicit lyrics: YES.** Tim confirmed 2026-12-16 that all three songs (Out of Network, Screen Time, Take Two) have explicit lyrics. Declare this in the Steam content survey / mature-content questionnaire. The game has no explicit-music toggle, clean-lyrics option or content-rating setting (checked 2026-12-16), so they play in every match. The 4 older songs are not recorded as explicit either way.

**2026-12-16 (later): match playlist is now only the three Prompt Mob songs** (Out of Network, Screen Time, Take Two), per Tim. In Game Loop, Chain Link, Blacktop Legend and No Pads are no longer in `match_playlist.tres`; their files stay in the repo, unused in matches. Menu (`main_menu.ogg`) and victory (`run_it_back.ogg`) songs are unchanged. Steam disclosure still lists every Suno song, but only the shipped-in-match ones need the explicit-lyrics check above.
