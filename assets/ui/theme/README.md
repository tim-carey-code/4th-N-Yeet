# Molten Steel UI theme

The project theme (`project.godot` → `gui/theme/custom`) for the Molten Steel look picked in #788 and built in #794 (art bible section 6, frames in `art/concept/ui-style-frames/`, look B). Every Control in the game uses it unless a screen overrides a style.

## Files

| File | What |
| --- | --- |
| `molten_steel_theme.tres` | The theme. **Generated, do not edit by hand.** |
| `data/ui/molten_steel_tokens.tres` | Colours, shapes and type sizes the theme is built from. Edit these. |
| `scripts/ui/theme/molten_steel_theme_builder.gd` | Turns the tokens into the theme. |
| `tools/ui/build_molten_steel_theme.gd` | Rebuilds the `.tres`: `godot --headless --path . -s res://tools/ui/build_molten_steel_theme.gd` |
| `scripts/ui/theme/steel_plate_style.gd` | `SteelPlateStyle`, the style box behind every plate, button, focus bar and outline (chamfer, 8 degree slant, gradient, bevel, rivets, team stripe, glow). |
| `scripts/ui/theme/molten_steel.gd` | `MoltenSteel` helpers for screens (below). |
| `scripts/autoload/ui_fx.gd`, `data/ui/ui_fx_tuning.tres` | `UiFx` autoload: focus clank and sparks on every focus move, press punch on every button, `UiFx.slam_in()` for screens. |
| `assets/ui/fonts/` | Russo One, Black Ops One, Oswald, with their OFL licences. |
| `scenes/dev/ui_theme_gallery.tscn` | Every control and variation on one screen. Run it to check a change. |

`tests/scripts/ui/theme/molten_steel_theme_test.gd` fails if the `.tres` no longer matches a fresh build, so re-run the tool after editing tokens or the builder.

## Using it on a screen (#795-#797)

- Plain controls need nothing: a `Button`, `PanelContainer`, `TabBar`, `HSlider`, `CheckBox`, `OptionButton`, `LineEdit` or `ProgressBar` is already steel with a molten focus bar. Do not add `StyleBoxFlat` overrides; they hide the look.
- Text: `label.theme_type_variation = MoltenSteel.HEADLINE` (chrome headline, molten halo), `SCORE` (Black Ops One for scores, clocks, down and distance), `MOLTEN` (amber callouts), `PROMPT` (tracked Oswald for button prompts). Plain labels are Oswald in rivet silver.
- Panels: `PanelContainer` is a riveted plate; `MoltenSteel.PLAIN_PANEL` has no rivets; `MoltenSteel.PROMPT_BAR` is the bottom bar for button prompts.
- Team blocks: `add_theme_stylebox_override(&"panel", MoltenSteel.team_plate_style(kit.primary))`.
- Bandits-owned screens: `button.theme_type_variation = MoltenSteel.TEAL_BUTTON` for a teal focus bar.
- A screen that scales its buttons with the window calls `MoltenSteel.style_button(btn)` to get per-button copies it can resize (`set_corner_radius_all` sets the chamfer).
- When a screen or panel opens, call `UiFx.slam_in(panel)`.
- Keep wrap-around focus: `FocusWrap.wrap_vertical(buttons)` on every vertical list.
- Pressed or toggled-on items are chrome; only the focused item is molten.
