# UI style frames (Haymaker, issue #788)

Three candidate looks for the menus and HUD. Each look has the same three screens at 1280x800 (Steam Deck size): the main menu, the play-call screen (which carries the big between-plays scoreboard) and the live HUD during a play. A CEO picks one look; the pick then goes into `art/bible.md` (UI section) and drives the Wave 3 rebuilds (#794-#797).

These are mock-ups only. No game code changed. The game backgrounds are crops of a December 15 in-game screen capture (old camera, current field), shown so the UI is judged against the real game. All play names are placeholders.

| File | What |
| --- | --- |
| `look-a-back-alley-*.png` | Look A: Back Alley Poster |
| `look-b-molten-steel-*.png` | Look B: Molten Steel |
| `look-c-comic-knockout-*.png` | Look C: Comic Knockout |
| `*-sheet.png` | The three screens of one look side by side |
| `src/` | The HTML and CSS each frame was rendered from (see "Rebuild" below) |

## What every look shares

- **Controller first.** One item is always focused and it is the loudest thing on screen: bigger, tilted or glowing, with a hard shadow. Every screen shows its button prompts in a bottom bar. LB and RB page the play categories.
- **Play call is quicker.** The 3x3 grid stays (GDD 06), but the bottom bar gives one-button shortcuts: A calls the focused play, X repeats the last play, Y takes the coach's pick, B calls a timeout. The focused play is the centre tile so a player can reach any tile in one move.
- **Big scoreboard between plays, almost nothing during the play.** The play-call screen holds the full scoreboard: logos, abbreviations, scores, quarter, game clock, the 40-second play clock, down and distance, ball spot, timeouts left and both Yeet Meters (GDD 11). During the play the HUD is only a small score bug in the top-left corner with a thin Yeet Meter under it, the turbo arc under the controlled player, receiver button icons on pass plays, and a short style callout on big moments.
- **Team colours** use the exact art bible hex values (Wreckers Molten Orange `#E8590C`, Bandits Riptide Teal `#0FA3B1`). UI accent colours never replace them.
- **All fonts are free for commercial use and can be embedded in the game** (checked 2026-12-15 from each font's package licence field): SIL Open Font License 1.1, except Permanent Marker, which is Apache 2.0. Whichever look wins, its font licence texts must ship with the game.

## Look A: Back Alley Poster

Street posters wheat-pasted on concrete. Torn paper, masking tape, spray paint and marker.

- **Fonts:** Anton (headlines, numbers; OFL), Permanent Marker (hand-written callouts and jokes; Apache 2.0), Barlow Condensed 700 (small text and prompts; OFL).
- **Colours:** paper `#F1EBDD`, ink `#121212`, hazard yellow `#FFD60A` (focus), spray pink `#FF2E88` (hot route, play clock, callout shadow), plus team colours. Dark desaturated concrete behind everything.
- **Panels and buttons:** torn-paper strips with jagged edges, each tilted a degree or two off straight, with tape on corners. Focused item turns hazard yellow, tilts harder, grows and gets a marker arrow. Timeouts are tally marks. The Yeet Meter is a glowing yellow spray stripe.
- **Motion ideas:** panels slap on from off-screen with a little overshoot and a paper flutter; focus change re-sprays the yellow behind the new item in about 0.1 s; callouts are scrawled in stroke by stroke, then drip.
- **Sound ideas:** spray-can hiss on focus change, tape rip on confirm, marker squeak on the callout, paper slap when a panel lands.
- **Fits:** the "street, not stadium" pillar most directly. Hand-made texture keeps it from looking like a template. Risk: the paper noise and tilted strips can look messy if overused; keep tilts small on dense screens (Franchise, Settings).

## Look B: Molten Steel

Riveted steel plates, chrome lettering and molten-orange heat. Heavy and industrial, the loudest light in the scene is the UI.

- **Fonts:** Russo One (headlines, menu items; OFL), Black Ops One (scores, clocks, down and distance; OFL), Oswald 500 (small text and prompts; OFL).
- **Colours:** steel `#2B2F33` to `#4A5057` plate gradient, rivet silver `#A7ADB2`, soot `#0D0E10`, molten `#FF6A13` to `#FFB000` glow (focus, play clock, Yeet Meter, hot route), plus team colours as a stripe under each team plate.
- **Panels and buttons:** chamfered steel plates with rivets and bevel highlights, slanted 8 degrees forward. The focused item becomes a glowing molten bar with a chrome edge. Chrome headline text, hazard-stripe tags. Receiver icons are steel diamonds.
- **Motion ideas:** plates slam in and shake slightly on landing; sparks shower off the focused item when focus moves; the play clock glows hotter below 10 s; callouts stamp in with a white-hot slash across the screen.
- **Sound ideas:** metal clank on focus change, heavy slam plus hiss on confirm, forge whoosh on callouts, low furnace rumble under the menu.
- **Fits:** the arcade-energy pillar and the "big and bulky" body direction. Reads cleanest at small sizes of the three. Risk: leans toward the Wreckers' identity; Bandits screens may need a cooler variant (teal glow) so the UI does not look like one team's home.

## Look C: Comic Knockout

Pop-art comic panels. Thick black outlines, hard offset shadows, halftone dots and starbursts. Bright and cartoon-loud.

- **Fonts:** Bangers (headlines, team names, callouts; OFL), Bungee (buttons, numbers, glyph letters; OFL, already the Bandits wordmark font), Barlow Condensed 800 (small text and prompts; OFL).
- **Colours:** comic yellow `#FFE14D`, punch red `#FF2D3D`, ink `#101010`, white, cyan `#22D3EE` for spare accents, plus team colours. Menus sit on a yellow ray burst; in-match screens put halftone over the field.
- **Panels and buttons:** white panels with 5 px black outlines and 6 to 10 px hard shadows, skewed 10 degrees. Focused item turns red with yellow outlined text, tilts and gets speed lines. The play clock and callouts are starbursts; "Bandits are cooking something" and receiver icons are speech bubbles. The Yeet Meter is a red and yellow candy stripe.
- **Motion ideas:** panels punch in with squash and stretch and a one-frame white impact flash; focus change pops the new item with a small bounce; callouts burst in large, hold, then shrink away; the screen does a tiny shake on confirm.
- **Sound ideas:** cartoon whoosh on focus change, punchy "thwack" on confirm, rubbery pop on callouts, crowd "ohhh" sting under big moments.
- **Fits:** "logos and UI are flat vector with thick dark outlines" (art bible section 1) and the most over-the-top of the three. Risk: the brightest look; it has to stay readable over the field without halftone becoming noise, and it is furthest from the gritty street environments.

## Rebuild

The frames are HTML rendered to PNG with Playwright's Chromium at 1280x800. To change one: copy `src/` somewhere, put the fonts in `src/fonts/` (`npm i @fontsource/anton @fontsource/bangers @fontsource/black-ops-one @fontsource/bungee @fontsource/permanent-marker @fontsource/russo-one @fontsource/barlow-condensed @fontsource/oswald`, then copy `node_modules/@fontsource` to `src/fonts`), add `wreckers.png` and `bandits.png` from `assets/ui/logos/hud/`, and run `node render.js <look>.html <prefix>`. The in-game backgrounds (`field_wide.png`, `field_live.png`) are in `src/`.
