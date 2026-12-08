# 0012: A takeaway downed in the defender's own end zone is a touchback

**Status:** accepted (Dec 2026). Chosen by Tim in the project thread, 2026-12-08.

**Decision:** When the defense takes the ball (interception or recovered fumble) and the player with it is downed in his own end zone, it is a **touchback**. Nobody scores, and his team starts a drive at its own 10 (the normal drive start). A carrier from the team that had the ball at the snap who is downed in his own end zone is still a safety.

**Why:** GDD 03 had no rule for it, and the football default would be a safety for the offense. Interceptions in the end zone are common in arcade football, and giving up 2 points for making a good one would feel like a punishment.

**Consequences:**
- `MatchRules` (`scripts/match/rules.gd`, issue #22) reports it as a TURNOVER and scores nothing. The restart spot is `RulesConfig.drive_start_yd`, so there's no new data field.
- GDD 03's rules table gets a Touchback row.
- A defender who takes the ball in his own end zone and runs it out is not affected: the play is spotted where he is downed.
