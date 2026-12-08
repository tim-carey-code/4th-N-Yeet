# 0014: Teams do not change ends

**Status:** accepted (Dec 2026). Signed off by Tim in the project thread, 2026-12-08, on the Game Designer audit of guessed values (#117).

**Decision:** Team 0 attacks one end of the field and team 1 the other for the whole game, including overtime. Teams do not switch ends at the half or between quarters. Possession changes the direction of play only through the team that has the ball.

**Why:** GDD 03 was silent and the match scene already works this way. On an 80 yd capsule field with no wind, sun or sloped turf, changing ends adds nothing to play and would flip the camera and HUD mid-game. Revisit only if the end-zone art turns out to be asymmetric.

**Consequences:**
- No code change. The field frame comment in `scenes/match/match.gd` is the current behaviour.
- GDD 03 does not need a new rule row beyond this record.
- If a future arena has a real home-side advantage (a different wall, a crowd end), supersede this record.
