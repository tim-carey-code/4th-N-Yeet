# Rules of the game

Our rules follow the spirit of arcade street football: 7v7, no penalties, no kicking game, a first-down line 15 yards past the line of scrimmage (11v11: 10 yards), and a 1-point run or 2-point pass after touchdowns. We add a game clock and a 40-second play clock, which arcade street football often leaves out.

**Core rules**

| Rule | Our version |
| --- | --- |
| Team size | 7v7 on the field. Roster of 10 (7 starters + 3 bench). Players go both ways: each has an offense and a defense position. |
| Start of drive | No kickoffs. Every drive (game start, after scores, start of 2nd half) begins at the receiving team's own 10. |
| First downs | Capsule 7v7: 15 yards to gain from the line of scrimmage, which is the ball's spot on 1st down, rounded to the nearest whole yard. Reach the line and you get a fresh set of 4 downs. 11v11: the same, with 10 yards to gain. See `docs/decisions/0011-first-down-systems.md`. |
| Downs | 4 downs to reach the next line. Fail and the other team takes over at the spot. No punts, no field goals. |
| Forward passes | One per play, thrown from behind the line of scrimmage. |
| Laterals | Unlimited backward or sideways pitches, any time, by anyone. A dropped lateral is a live fumble. |
| Penalties | None. No holding, no pass interference, no late-hit flags. |
| Turnovers | Interceptions and fumbles are returnable. Turnover on downs at the spot. |
| Touchdown | 6 points. |
| Safety | 2 points; the scoring team then starts a drive at its own 10. |
| Touchback | A defender who takes the ball and is downed in his own end zone: no points, his team starts a drive at its own 10. See `docs/decisions/0012-touchback-after-takeaway-in-own-end-zone.md`. |
| Out of bounds | There is none: walls are the boundary. A carrier pinned against a wall by a defender for 1 second is down. |
| Injuries | None. |

**Conversions after a touchdown** (the scoring team picks the try on the play-call screen, which is the next play; it is a normal play marked as the try):

| Try | Spot | Rule | Points |
| --- | --- | --- | --- |
| Run try | Opponent 5 | Forward passes disabled. Run, scramble or lateral it in. | 1 |
| Pass try | Opponent 10 | Ball must cross the goal line via a completed forward pass (yards after catch and laterals after the catch count). | 2 |
| Defensive return | Either try | Defense returns an interception or fumble to the other end zone. | 2 to defense |

**Clocks**

- **Game clock:** 4 quarters, 3:00 each by default (option: 2 to 5 minutes, whole minutes; settings enforce it, issue #60). The clock runs only during live play, plus a 5-second runoff after each play to keep games near 20 minutes. No runoff in the final 1:00 of each half. The try after a touchdown is a normal play for the clock: it runs while the try is live and takes its runoff (Tim, 2026-12-08). A touchdown on the last play of a period still gets its try, with the clock at 0:00; the period ends at the try's whistle.
- **Timeouts:** 2 per team per half. A timeout cancels the runoff.
- **Play clock:** 40 seconds, starting at the whistle. It covers play selection and the pre-snap phase. If it hits 0 during selection, the AI-suggested play is chosen. If it hits 0 at the line, the ball is snapped automatically. If it hits 0 during selection, the line gets 5 more seconds before the snap. No delay-of-game penalty.
- **Alternative game length (option):** "First to X" (21, 28 or 35 points), no game clock, as a score-target game.

**Overtime:** alternating possessions from the opponent 30, each followed by a conversion, until one team leads after equal possessions. No game clock in OT; play clock still applies.

**Mercy rule (option, off by default):** game ends if a team leads by 35 or more after the 3rd quarter.

**Yeet Meter (Style & Gamebreaker Economy; see `docs/decisions/0016-yeet-meter-style-risk-economy.md`, data in `data/rules/yeet_meter_tuning.tres` and `data/rules/tackle_tuning.tres`):** style moves, big hits, wall plays, laterals, and open-field taunts fill a per-team meter from `0` to `100`.

*Style / Yeet Point values (starting tuning):*

| Event | Points | Notes |
| --- | --- | --- |
| Touchdown | `30` | Scoring team |
| Interception | `30` | Intercepting team |
| Forced fumble | `25` | Tackling / stripping team |
| Wall catch | `20` | Catching team |
| Big hit | `20` | Defending team |
| Sack | `20` | Sacking team |
| Hurdle or truck beat tackle | `18` | `1.5x` (`27`) when performed as a style move (`LT + move`) |
| Wall juke (i-frames beat tackle) | `15` | Always pays `1.5x` (`22.5`) |
| Juke, spin, or stiff arm beat tackle | `12` | `1.5x` (`18`) when performed as a style move (`LT + move`) |
| Open-field taunt completed | `12` | Requires running speed during `LIVE` play; finishes `0.6 s` without getting hit or cancelling; capped at 1 award per team per play |
| Completed lateral pitch | `10` | Awarded on `lateral_caught` (dropped laterals pay `0`) |

*Decay rules:*
- At the end of any play in which a team gained `0` Yeet points, its meter decays by `4.0` points (floored at `0`).
- Decay is skipped if the team gained any points that play, if the meter is already full (`100`), or while a cash-in is active.

*Cash-in effects (requires full meter, `100%`). These are today's numbers; decision `0021` makes the cash-in close to unstoppable for the whole drive, and issue #789 replaces this list when it lands:*
- **Duration:** One possession (ends on possession change, or after `8` plays if possession never flips). Meter empties to `0` on activation.
- **Offense:** `+8%` to speed, break-tackle, and catching ratings (`+11.5%` human carrier speed), plus **one unstoppable tackle shrug-off** (first down-by-contact tackle becomes a broken tackle).
- **Defense:** `+8%` to speed and catching ratings (`+11.5%` human defender speed), plus **one guaranteed strip attempt** (first strip swipe forces a fumble).

*Risk / reward fumble & strip multipliers (`TackleTuning`):*

| Carrier state | Fumble chance multiplier (on down outcome) | Strip chance multiplier | Notes |
| --- | --- | --- | --- |
| Standard carry | `1.0x` | `1.0x` | Base `0.03` wrap / `0.12` big hit (`+0.10` big-hit attempt, `+0.10` if out of Turbo on big hit) |
| Mid-style-move (`LT + move`) | `2.5x` | `1.0x` | Clamped `<= 1.0`; applies if tackler beats the style move |
| Mid-taunt | `3.0x` | `2.0x` | Clamped `<= 1.0`; taunting in the open field is high-risk, high-reward |
