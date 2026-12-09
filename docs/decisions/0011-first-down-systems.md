# 0011: First-down lines: own 20 / midfield / opp 20 on the capsule, 10 to go on 11v11

**Status:** accepted (Dec 2026). Chosen by Nick in the team chat, 2026-12-08.

**Amended (Dec 2026, #278):** Nick tightened the capsule to a 50 yd field (8 yd end zones, 32 yd wide) and chose **15 yd to gain, dynamic**, for it, in the issue comments, 2026-12-09. The fixed 20/40/60 lines are no longer used by the capsule. The line of scrimmage works as it does on 11v11 (below), with 15 yd to gain instead of 10: from the own-10 drive start the first line is the 25. 11v11 keeps 10 yd. The fixed-line system stays in `ArenaData` and the rules for any arena that lists `first_down_lines_yd`. The capsule bullet below is the original decision, kept for history.

**Decision:**
- **Capsule 7v7 (80 yd field):** fixed first-down lines at **own 20, midfield (the 40) and opponent 20**. That is 20, 40 and 60 yd from a team's own goal line. The lines are 20 yd apart, with 20 yd to score after the last one. The set is symmetric, so both teams use the same three painted lines.
- **11v11 (100 yd field):** no fixed lines. The **line of scrimmage** is the yard marker the ball is placed on for 1st down, before the first play of the set of downs. The line to gain is **10 yd past it**. The ball is placed on the **nearest whole yard** (rounded), never on a goal line, so the line of scrimmage and the line to gain are always whole yards (Tim, 2026-12-08).
- **Both fields:** white yard lines every 10 yd. The first-down lines are bolder, and a different colour.

This replaces the earlier capsule layout of own 30, opponent 30 and opponent 10.

**Why:** a symmetric layout gives both teams the same landmarks, with midfield as one of them. That's easy to read from the camera, and drives get a steady 20-yd rhythm. 11v11 plays like classic football, where the 10-yd target follows the ball.

**Consequences:**
- Each arena's data says which system it uses:
  - `ArenaData.first_down_lines_yd` holds fixed lines;
  - `first_down_distance_yd` holds the 11v11 distance;
  - `uses_fixed_lines()` reports which applies.
  - `validate()` requires exactly one system.
- The rules (#22) read the system from the arena and need no hard-coded lines. For 11v11 they must record the line of scrimmage at each new set of downs, and the HUD (#27) needs a moving line-to-gain marker.
- Drives still start at the own 10, so the first capsule line is 10 yd away.
- The overtime start (from the opponent 30, GDD 03) is a separate rule and doesn't change.
