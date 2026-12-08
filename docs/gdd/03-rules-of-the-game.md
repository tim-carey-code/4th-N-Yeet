# Rules of the game

Our rules follow the spirit of arcade street football: 7v7, no penalties, no kicking game, fixed first-down lines painted on the field (11v11: 10 yards to gain from the line of scrimmage), and a 1-point run or 2-point pass after touchdowns. We add a game clock and a 40-second play clock, which arcade street football often leaves out.

**Core rules**

| Rule | Our version |
| --- | --- |
| Team size | 7v7 on the field. Roster of 10 (7 starters + 3 bench). Players go both ways: each has an offense and a defense position. |
| Start of drive | No kickoffs. Every drive (game start, after scores, start of 2nd half) begins at the receiving team's own 10. |
| First downs | Capsule 7v7: fixed first-down lines at own 20, midfield and opponent 20 (20 yards apart, then 20 to score). Cross one and you get a fresh set of 4 downs to reach the next. Pass two lines on one play and you skip ahead. 11v11: 10 yards to gain from the line of scrimmage, which is the ball's spot on 1st down, rounded to the nearest whole yard. See `docs/decisions/0011-first-down-systems.md`. |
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

**Yeet Meter (our take on the arcade hype meter; working name, the other option is The Sauce Pan):** style moves, big hits, wall plays and taunts fill a team meter. When full, the team can cash it in for one possession: +10% to speed, break-tackle and catch ratings, and one unstoppable move (offense) or a guaranteed strip attempt (defense). Taunting in the open field before the end zone can be punished: a taunting carrier is easier to strip.
