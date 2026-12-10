# 0016: Yeet Meter style-move risk, taunts, and lateral fill

**Status:** proposed (Dec 2026). Requested by Nick in issue #270; pending CEO sign-off on PR #335.

**Decision:** Extend the existing `YeetMeter` and `Tackle` systems (without replacing `YeetMeter`) with a unified style risk/reward loop:
- **Active style moves (`LT` / `Ctrl` + move):** Beats-tackle events pay `1.5x` Yeet points (`style_fill_multiplier`), while getting tackled mid-style-move multiplies fumble odds by `2.5x` (`style_move_fumble_multiplier`, clamped `<= 1.0`).
- **Open-field taunts:** Holding bare `LT` / `Ctrl` past `0.15 s` while carrying at running speed (`>= min_speed_mps`) during `LIVE` play starts a `0.6 s` taunt (`15%` speed cost, `1.5 s` cooldown). Getting tackled mid-taunt multiplies fumble odds by `3.0x` and strip odds by `2.0x`. Finishing the full taunt awards `12` Yeet points, capped at **1 taunt award per team per play** (`max_taunts_per_play = 1`) so a carrier cannot farm the meter.
- **Completed laterals:** Catching a lateral pitch (`Ball.lateral_caught`) awards `10` Yeet points; dropped/fumbled laterals award `0`.
- **Style stiff-arm toss (issue #391):** a style stiff arm that beats a tackler also tosses that tackler aside (`style_stiff_arm_toss_mps`, `style_stiff_arm_toss_pop_mps`). It is the only style move with an extra effect on the field; every style move keeps the plain move's evade odds.

**Why:** Arcade moves, laterals, and taunts need a real risk/reward trade-off tied into the Yeet Meter. Capping taunt awards at one per play and requiring running speed + `LIVE` play prevents standing-around farming and pre-snap abuse, while the `0.15 s` bare-hold delay prevents `LT + move` from accidentally burning taunt cooldown.

**Consequences:**
- `docs/gdd/03-rules-of-the-game.md` documents the Yeet/Style point table, decay rules, Gamebreaker offense/defense effects, and fumble/strip multipliers.
- All numeric values live in `data/rules/yeet_meter_tuning.tres`, `data/rules/tackle_tuning.tres`, and `data/players/carrier_move_tuning.tres` as starting guesses for the game-designer to balance.
