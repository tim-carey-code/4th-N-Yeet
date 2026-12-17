# 0021: A cashed-in Yeet Meter is close to unstoppable for the drive

**Status:** proposed (Dec 2026). Issue #783, part of Haymaker (#782). Tim decided this on 2026-12-15; Nick to confirm. Supersedes the "Cash-in effects" paragraph of `docs/gdd/03-rules-of-the-game.md`. `0004` (the name) and `0016` (how the meter fills, style risk and taunts) stay as they are. **Partly superseded by `0023`** (one play, one shrugged tackle).

**Decision:** Cashing in a full Yeet Meter starts **Yeet mode**, a short stretch where that team is close to unstoppable and everyone watching can see it.

- **Activation** is a moment: play freezes for a beat, the camera pushes in on the player, a sting plays and the screen tints while the mode is active.
- **On offense:** unlimited turbo, and the carrier breaks every one-on-one tackle. A gang tackle, a forced fumble by a defense that is also in Yeet mode, or going out of bounds still stops him.
- **On defense:** big hits and strips force fumbles far more often, and blockers are shed fast.
- **Duration:** until the drive ends (a score, a turnover or a change of possession).
- **Both teams:** the CPU cashes in under the same rules. If both teams are active at once the effects cancel and both end.

**Why:** The meter is the reward for playing with style. Today it pays +8% ratings, +11.5% speed and one free broken tackle, which a player cannot see or feel. A reward this small gives no reason to take the fumble risk that style moves and taunts carry (decision 0016).

**Consequences:**
- The numbers live in `data/rules/yeet_meter_tuning.tres` and `data/rules/tackle_tuning.tres` and are tuned by playtest. The build is issue #789, with a before and after AI-vs-AI sim; `docs/gdd/03-rules-of-the-game.md` gets the final numbers in that PR.
- Scores will swing harder. The comeback and difficulty tuning may need another pass after #789.
- The two-tier meter stays; tier 2 can make the mode last longer or hit harder, decided in #789.
- Works the same for 7v7 and 11v11.
