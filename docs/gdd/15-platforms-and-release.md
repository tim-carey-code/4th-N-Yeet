# Platforms and release

We ship on Steam with native Windows and Linux builds, and aim for the Steam Deck Verified badge from the first prototype rather than retrofitting it. Publishing costs a $100 Steam Direct fee per game, which Valve pays back once the game earns $1,000 ([Steamworks: Steam Direct fee](https://partner.steamgames.com/doc/gettingstarted/appfee)).

**Builds**

- **Windows x86\_64** and **Linux x86\_64** exported from Godot by CI on every merge to main.
- Steam Deck runs the native Linux build. Also test the Windows build under Proton, since some players will force it.
- One Steam depot per OS; branches for `default`, `beta` and `internal`.

**Steam Deck Verified checklist** (build these in early; most are painful to add late) ([Steamworks: Deck compatibility](https://partner.steamgames.com/doc/steamdeck/compat)):

- [ ] Every menu and feature works with the controller only, using the default controller configuration
- [ ] Only Deck/controller glyphs show when playing with the Deck's controls (no keyboard prompts)
- [ ] Smallest text is at least 9 px tall at 1280x800; set a font size standard on day one
- [ ] Runs at 1280x800 (16:10) by default with a playable frame rate on the Deck preset
- [ ] Naming players or saves opens Steam's on-screen keyboard automatically (Steamworks keyboard API via GodotSteam)
- [ ] No launcher, no mouse-only screens, no touchscreen requirement

Deck Verified games are also automatically Verified on Valve's Steam Machine, which is a free extra audience.

**Steam store and launch tasks**

- [ ] Form a company and open the Steamworks account in its name (see legal)
- [ ] Pay the Steam Direct fee; fill in tax and bank info
- [ ] Store page live as "Coming Soon" early (6+ months before launch) to collect wishlists
- [ ] Capsule images at Steam's required sizes, trailer, 5+ screenshots, short and long descriptions
- [ ] Content survey, including the **AI-generated content disclosure**: Steam asks developers to disclose generative AI content that players see or hear, while background efficiency tools like coding assistants don't need disclosure ([PC Gamer](https://www.pcgamer.com/software/ai/steam-updates-ai-disclosure-form-to-specify-that-its-focused-on-ai-generated-content-that-is-consumed-by-players-not-efficiency-tools-used-behind-the-scenes/)). Our logos, models and any AI audio count as player-facing.
- [ ] Playable demo for a Steam Next Fest
- [ ] Achievements (20 to 30), Steam Cloud saves, controller configuration published
- [ ] Set the app up as free to play; cosmetic price list with regional pricing; store page flags in-game purchases
- [ ] Day-one patch plan and a bug-report path (Discord or Steam forums)
