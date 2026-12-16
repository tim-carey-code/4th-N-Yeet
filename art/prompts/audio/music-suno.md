# Music, main menu and in-match loop (Suno)

- **Date:** 2026-12-16 (Tim sent the files in the project thread)
- **Tool:** Suno (AI music generator), run by Tim. **Steam AI disclosure item.**
- **Prompts, Suno plan and version:** not recorded yet. Tim to add them here (the Suno plan matters for commercial rights: songs made on a paid plan are owned by the subscriber, free-plan songs are not).
- **Used in:** `assets/audio/music/main_menu.ogg` (main menu, "4th N Yeet", 43 s) and `assets/audio/music/in_game_loop.ogg` (matches, "in game loop", 66 s, instrumental). Played by `MusicLoop` on the Music bus, looped.
- **Source files:** Tim's WAVs (48 kHz stereo), converted with `ffmpeg -c:a libvorbis -q:a 6` to keep the repo small. Imported with loop on.
- **Open:** the loop points are the file ends; if either song has an audible gap or click on repeat, Tim should say so and we will trim or crossfade. The in-match level (`MATCH_SONG_DB`, -6 dB) is a guess.
