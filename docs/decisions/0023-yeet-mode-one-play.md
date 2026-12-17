# 0023: Yeet mode lasts one play and shrugs one tackle

**Status:** decided by Tim (2026-12-16). Issue #905. Supersedes the **Duration** line and the "breaks every one-on-one tackle" part of `0021`; the rest of `0021` stays.

**Decision:**
- Yeet mode lasts **one play** (Tier 1 and Tier 2 Super Yeet alike). A turnover or a change of possession still ends it.
- On offense the Yeet carrier breaks **only the first one-on-one tackle of the play**; the next one-on-one tackle lands. A gang tackle still stops him at once.

**Why:** Tim's playtest: a whole drive of Yeet mode is too strong. The defense probe (`tools/godot/defense_probe.tscn`) showed that while the offense was in Yeet mode, 31 of 72 solo tackles by a human defender bounced, and the offense gained 10.7 yd a play instead of 6.4. A lone defender had no way to win for up to 8 plays.

**Consequences:**
- Numbers: `max_active_plays = 1`, `tier2_max_active_plays = 1` in `data/rules/yeet_meter_tuning.tres`; `yeet_breaks_per_play = 1` in `data/rules/tackle_tuning.tres` (0 brings back "every tackle").
- Tier 2 now differs from Tier 1 only by its bigger boosts. Whether Super Yeet needs more is open for the next playtest.
