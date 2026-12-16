# 0022: Style moves pay off on the field, not only in meter points

**Status:** proposed (Dec 2026). Tim asked for it after a playtest on 2026-12-16 ("the Yeet meter might need some kind of rework so that it feels rewarding to use the style modifier, animation wise and advantage wise"); he decides by playtesting the PR. Part of Haymaker (#782). Supersedes one line of `0016`: "every style move keeps the plain move's evade odds". The rest of `0016` (the fumble risk, taunts, laterals) and `0021` (Yeet mode) stay.

**Decision:** A style move (`LT` / `Ctrl` + move) is the stronger move, not only the flashier one. Its fumble risk stays, and it buys:

- **Better odds:** a flat bonus on every evade chance the move rolls (`style_evade_bonus`), a longer and wider freeze on the style juke, a longer reach on the style stiff arm and the style dive.
- **A beaten tackler stays down:** he falls like a hurdled tackler and gets up slowly, so beating him actually takes him out of the play. The style stiff arm keeps its toss.
- **A bigger burst:** more top speed for longer and more turbo back than the plain ankle breaker.
- **A visible moment:** gold afterimages and ribbons behind the carrier through every style move (outside Yeet mode too, in a different color from Yeet orange), and when it beats a tackle a short slow-mo, a camera punch and a gold flash.
- **The meter:** style beats pay `2x` (was `1.5x`), and style plays still bank part of their points while the team's own Yeet mode is on, so playing with style is how a team earns its next Yeet mode sooner.

**Why:** Before this, a style move had `2.5x` the fumble risk and the same odds as the plain move. Its only reward was six more meter points on a 100-point meter, shown on a thin bar. The trade was a bad one, and players could not see or feel what they got for it.

**Consequences:**
- The numbers live in `data/players/carrier_move_tuning.tres` (`style_*`), `data/rules/style_award_rules.tres`, `data/rules/yeet_meter_tuning.tres`, `data/match/presentation_juice.tres` and `data/players/yeet_fx_tuning.tres`. All are guesses, over-tuned for the playtest. `docs/gdd/03-rules-of-the-game.md` and `05` carry them.
- Setting `style_evade_bonus` to `0`, `style_beat_knocks_down` to `false` and the burst and flare values to `0` gives back the old behavior.
- The CPU benefits the same way whenever it uses style moves; making the CPU use them is separate work.
- Works the same for 7v7 and 11v11.
