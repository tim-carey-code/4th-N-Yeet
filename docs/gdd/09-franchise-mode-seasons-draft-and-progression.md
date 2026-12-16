# Franchise mode: seasons, draft and progression

Franchise mode is a multi-season run with one team: a short season, playoffs, then an offseason draft. Every game is a little harder than the last, and every win earns team XP that turns into attribute points you can spend on any player.

**League:** 8 teams. The Wreckers and Bandits have hand-made rosters used in Exhibition mode (and as the position template for Franchise rosters), while in Franchise every team builds its roster through the draft (the other 6 teams also use matching prompt templates for logos, colors, and jerseys). With only 2 teams, a season repeats the same matchup and gets stale fast, so the 6 extra teams are a 1.0 requirement.

**Season structure**

1. **Preseason:** pick your team (or later, create one). Every team starts empty and fills all 10 roster spots in a 10-round snake **Street Draft** (80 picks) from a 96-prospect pool alongside the 7 AI teams (leaving 16 undrafted prospects for Free Agency). Then 1 preseason game against a random league team: it earns XP and shows how your roster plays, but doesn't count in the standings. The regular season starts right after.
2. **Regular season:** 7 games, one against each team (round robin).
3. **Playoffs:** top 4 records. Semifinal, then the Championship.
4. **Offseason:** aging and natural growth, retirements at a randomized age (each player rolls a hidden retirement age between 31 and 38 when created, most often 33 to 35; the game tags a player "final season" one year ahead so it never comes as a surprise), then the 2-round **Rookie Draft**. Roster cap of 10 means cutting someone to make room.
5. Next season starts harder (see the difficulty ramp).

**Difficulty ramp**

Each difficulty level is a profile (see the AI section). The season blends between them with one number, d, from 0 to 1:

```latex
d_g = d_{start} + (d_{end} - d_{start}) \cdot \frac{g}{G - 1}
```

where g is the game index (0 for the first regular-season game; the preseason game plays at d\_start) and G is the number of games in the season (9 with playoffs). Example on Pro: d goes from 0.30 to 0.50 across season 1, then each new season adds 0.10 to both ends, capped at 1.0. Opponent team ratings also rise by +1 overall every 2 games. The player sees this as a "Heat" level on the schedule screen, so the ramp feels intentional, not unfair.

**Team XP and attribute points**

| Source | XP |
| --- | --- |
| Win / loss | 100 / 40 |
| Each touchdown | 10 |
| Style points | 1 XP per 100 style points |
| Game challenge completed (e.g. "3 wall catches", "hold them under 14") | 25 each, 3 offered per game |
| Playoff win / Championship | 150 / 300 |

- **Level up** every 200 XP at first, +50 XP per level after (200, 250, 300...).
- **Each level = 1 attribute point.** Spend it on any rating of any player: +1 rating per point up to 85, 2 points per +1 above 85, hard cap at the player's potential (max 99).
- Unspent points carry over. A respec costs a full level.
- Players also gain small automatic growth in the offseason (young players more, 30+ players decline).

**Drafting**

- Prospects are generated: name, look, body, archetype, ratings, and a hidden **potential** grade (A to D).
- You only see a **rating range** at first (e.g. Speed 72 to 85). **Scout points** (earned from wins and challenges) narrow a prospect's ranges and reveal potential.
- AI teams draft by need + best available, with a little randomness so drafts differ.
- **Recruit after a win (optional rule):** beat a team in the playoffs and you may swap one bench player for one of theirs.

**Saves:** 3 franchise slots, autosave after every game and draft, Steam Cloud sync. Save files carry a version number so updates can migrate old saves.

**Stats and records:** box score after every game, season stat leaders, career stats per player, and franchise records (most TDs in a game, longest play, most wall catches). Cheap to build, and they make seasons feel like they matter.
