# Camera, HUD and presentation

The camera sits high behind the offense and always frames the ball plus the nearest threats. It moves on purpose for big moments (wall plays, big hits, touchdowns) and stays steady otherwise, so the game reads well on a 7-inch Steam Deck screen.

**Camera behavior by phase**

| Phase | Camera |
| --- | --- |
| Play select | Wide, high shot of both formations behind the menu |
| Pre-snap | Elevated behind the offense, about 12 m up and 14 m back, framing all 14 players |
| Dropback / pass | Leans toward the field side the QB faces; after the throw, eases toward the ball's landing point |
| Run / after catch | Low chase shot (#784): about 6 m behind and 4 m above the carrier with a wider lens (64 degrees vs 60), eased in over 0.5 s, so the carrier is about twice as tall on screen. Holding turbo adds a short field-of-view kick (+8 degrees, ramps in 0.25 s, eases out 0.5 s). Passes in the air keep the wide flight frame until the catch; the pocket, wall swing, whistle and celebration shots still apply. All numbers in `camera_tuning.tres` |
| Wall play | Brief side-angle swing and optional 0.3 s slow-mo, then back to standard |
| Big hit / touchdown | Hit-stop, shake, then a short celebration cam |
| Between plays | The camera holds on the play through a short post-play WHISTLE hold, then cuts to the play-call shot (Instant Replay of big plays: planned in #679) |

Camera code uses a framing target (the bounding box of the ball + 3 nearest players) with smoothing, so it never snaps. The open-source Phantom Camera add-on for Godot is worth trying before writing our own.

**Scoreboard (shown between plays, always)**

- Team logos, abbreviations and scores, quarter, game clock, **40-second play clock**, down and distance to the next first-down line ("3rd & 7"), ball spot, timeouts left, both Yeet Meters.
- During live play: a small score bug in a corner (can be hidden in options), turbo bar under the controlled player, receiver button icons on pass plays.

**Other presentation**

- Player name and number pop-up on big plays.
- Arcade announcer lines for big moments (wall catch, pick-six, hurdle, safety).
- Halftime and final stat screens; player of the game.
- Photo mode (pause, free camera, filters): cheap to build and great for marketing.
