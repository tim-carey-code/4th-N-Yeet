# Vision and scope

We are building a 3D arcade football game in Godot 4: arcade street football with walls, style moves and a season mode, plus fast play, big hits and turbo. It is single-player only, ships on Windows, Linux and Steam Deck, and launches with 2 fictional teams playing 7v7.

**Elevator pitch:** Seven-on-seven street football in walled urban arenas. Run up the wall, catch off the wall, hurdle a linebacker, then lateral to a teammate before the hit lands.

**Design pillars** (every feature is judged against these):

1. **Every play is a highlight.** Wall plays, jukes, spins, stiff arms, hurdles and laterals are always one button away.
2. **Pick up and play in 30 seconds.** Few rules, no penalties, readable camera, button-over-head passing.
3. **Your team, your guys.** Customizable players, draft, and attribute points make the roster feel owned.
4. **Fair arcade, not a sim.** Physics feel weighty but exaggerated. AI is beatable, then gets sharper as the season goes on.

**In scope for 1.0**

- 7v7 on a walled field, 2 fictional teams plus generated opponent teams for the season
- Exhibition (play now) and Season/Franchise mode with draft and progression
- Original 7v7 playbooks for offense and defense, with audibles
- Full PC options menu, keyboard/mouse and controller, Steam Deck verified-style controls

**Designed for, not built yet**

- 11v11: every system takes team size from data (formation files, roster size, field width), never a hard-coded 7
- More teams, more arenas, a create-a-team editor
- Local couch co-op/versus (cheap to add if input is per-device from day one, see the section on things we might have overlooked)

**Out of scope:** online multiplayer, real NFL teams/players/logos, anything for sale that affects gameplay.

**Business model:** free to play. The only things sold are cosmetic items that change how things look, never how anyone plays (see the business model section).
