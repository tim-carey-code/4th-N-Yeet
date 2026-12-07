# Business model: free to play, cosmetics only

The whole game is free: every mode, team, play and player. Money comes only from cosmetic items that change how things look and never give any advantage, in any mode.

**What we sell**

| Category | Examples |
| --- | --- |
| Uniforms | Alternate jerseys, throwback and neon colorways for any team |
| Player gear | Cleats, gloves, sleeves, headbands, visors, helmet styles and face masks, chains |
| Celebrations and taunts | New touchdown celebrations and taunt animations; they fill the Yeet Meter exactly like the free ones |
| Ball and field looks | Ball skins, end-zone paint, field themes; field size and walls never change |
| Presentation | Announcer voice packs, scoreboard themes |
| Bundles | Team packs that group the above |

**Never sold, in any form**

- Ratings, attribute points, XP or scout-point boosts
- Players, draft picks, plays or playbooks
- Turbo, stamina, difficulty skips or anything that saves grinding time
- Anything that makes a player harder to see or read: every jersey keeps strong team contrast, and every ball skin stays easy to track in the air

**Rules for a fair shop**

- Direct purchase at a clear price. No loot boxes or random paid rewards: some countries regulate them, and players distrust them.
- No ads, no energy timers, no "premium-only" modes.
- Plenty of free cosmetics earned by playing (challenges, championships, achievements), so free players get a full game.
- Preview everything on your own players before buying.
- Bought items work offline once owned; only buying needs a connection.

**How it works on Steam**

- Use the **Steam Inventory Service**, which keeps each player's items for us without running our own servers, and its Steam-hosted **Item Store** for selling ([Steamworks: Inventory Service](https://partner.steamgames.com/doc/features/inventory), [Item Store](https://partner.steamgames.com/doc/features/inventory/itemstore)). GodotSteam exposes the inventory calls.
- Each cosmetic is an item definition in Steamworks plus a matching data file in `/data/cosmetics/`. A `StoreService` autoload checks ownership at launch and caches it for offline play.
- Shop screen in the main menu; "try on" preview in create-a-player and the locker room.

**Risk to watch:** with no online play, nobody else sees your cosmetics, so players have less reason to buy than in online games. Measure purchase rates in the demo or early builds. If they are low, fallbacks are a paid supporter pack at launch or a low upfront price with cosmetics as extras.
