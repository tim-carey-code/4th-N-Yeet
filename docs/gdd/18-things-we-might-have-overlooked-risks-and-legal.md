# Things we might have overlooked, risks and legal

The biggest gaps in the original brief are a tutorial, couch multiplayer, the 6 extra league teams, a co-founder agreement, and IP distance from EA's NFL Street. The biggest project risk is animation: it is the most work, and agents can't judge whether it feels right.

**Features worth adding**

| Feature | Why | When |
| --- | --- | --- |
| Tutorial + practice field | Teaches receiver buttons, wall moves and audibles; new players quit without it | Alpha |
| Exhibition / quick play | The mode most people try first | Vertical slice |
| Local couch versus/co-op | Arcade football is a couch genre; Steam Remote Play Together then lets friends play online with no netcode | Design input per device now; ship post-launch |
| 6 extra league teams | A season against one opponent gets stale | Alpha |
| Neutral arenas (rooftop, schoolyard, warehouse) | Variety and different wall layouts | Beta or post-launch |
| Yeet Meter | Street's signature mechanic, minus the trademark | Vertical slice |
| Localization-ready strings | All text in translation tables from day one, even if English-only at launch | Prototype |
| Achievements and challenges | Cheap replay value; Steam players expect them | Beta |
| Create-a-team and editors | Long tail of player creativity | Post-launch |
| 11v11 mode | Already designed for; mostly data, AI and camera tuning | Post-launch |

**Top risks**

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Animation volume and quality (about 120 clips, many custom) | Moves look floaty or broken; schedule slips | One shared skeleton; prove the full pipeline on one character in pre-production; prototype with capsules; budget for a paid animation pack or freelance animator |
| AI-generated art drifts in style | Teams and players don't look like one game | Art bible + prompt library; Art Director agent reviews every asset; a CEO approves |
| Agents can't feel the game | Systems work but aren't fun | Weekly CEO playtests; outside playtesters from the vertical slice on |
| Player AI looks dumb | Breaks the arcade fantasy | Headless AI-vs-AI sims; AI work starts in the prototype, not at the end |
| Scope creep | Never ships | Each milestone has a must-have list; Producer flags anything new as "next milestone" |
| Code quality decays with many agents | Bugs, slow progress | Lead Engineer review, tests required, decision records, humans merge |
| Steam Deck performance | Loses Verified badge | Profile on Deck every milestone |
| Co-founder disagreement | Project or IP stuck | Signed agreement before real work starts |

**Legal and business (get a lawyer for the first two)**

- **Company and co-founder agreement:** form an LLC; put in writing ownership split, IP assigned to the company, who decides what, vesting, and what happens if one of you leaves.
- **Trademarks:** don't use "NFL", "NFL Street", "Blitz", real team names, logos or players anywhere in the game or its title. Don't copy EA's playbook names, diagrams, menus or the "Gamebreaker" name. Run trademark searches on the game title and all team names; consider registering the game title.
- **AI tools:** use a paid Meshy plan for private ownership; read the current commercial terms of GPT and Gemini image generation; keep a log of prompts and outputs. In the US, purely AI-generated images may get weak copyright protection, so meaningful human edits (vector cleanup, repainting, rigging) also protect us.
- **Mixamo:** fine inside the shipped game; never publish the raw files (never commit them to our public repo; no asset-pack mods containing them).
- **Public repo:** the GitHub repo is public (CEO decision, December 2026) under an "All rights reserved" notice (`LICENSE`). Anyone can see the code, design docs, AI art and prompt log. Never commit Mixamo or other files we may not redistribute, and run trademark searches before a title or team name is committed. Ask the lawyer whether the notice is enough, who it should name as owner once the company exists, and what the public AI art means for copyright. Who owns the IP, and whether to ever use an open license, waits for the co-founder agreement.
- **Fonts, music, voice:** keep license files for every font (open-license fonts are fine), and written licenses for music and voice work.
- **Steam AI disclosure:** list AI-generated player-facing content honestly in the content survey.

**Known costs to plan for:** Steam Direct fee ($100, recoupable), Meshy paid plan, GPT/Gemini subscriptions, a Steam Deck for testing if you don't have one, LLC filing, trademark search/filing, lawyer review, music and voice licenses, optional animation help.

**Open decisions for the CEOs**

- [x] Game title - 4th N Yeet
- [x] Helmets on or off - no helmets (decision `0020`, supersedes the earlier "randomized")
- [x] Mixed-gender rosters (needs a second base body) - No
- [x] Name for the hype meter - yeet meter or the sauce pan
- [x] Who owns Creative vs Technical - Nobody owns, just both
- [x] Couch multiplayer at 1.0 or post-launch - post launch
- [x] Price point - free + microtransactions
