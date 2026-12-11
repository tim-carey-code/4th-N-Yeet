# Boardwalk buildings and props (issue #448)

- **Date:** 2026-12-11
- **Tool:** Meshy (Tim's paid plan), exports uploaded by Tim to the project shared folder. Meshy prompts, task ids and credits were not provided, so none are recorded; if Tim has them, add them here.
- **Used in:** `assets/arenas/*.glb` below, placed by `scenes/match/arena_boardwalk.gd` (called from `ArenaDressing`), two of each behind the end stands, all facing the field. Visual only.
- **Licence note:** Meshy paid plan gives private ownership (GDD 13). The models carry painted signs ("Neon Raccoon Arcade", "Hot Dogs Snack Shack", "Tickets") that are in-world fiction, not real brands.
- **Status:** in the game.

## Source files and results

Raw Meshy downloads stay outside the repo (the shared project folder). All were baked with `tools/python/bake_prop.py --texture-size 1024` (base colour, ORM and normal baked onto fresh xatlas UVs).

| Game file | Meshy source file | Raw tris | Shipped tris | Size (X x Y x Z m) |
| --- | --- | --- | --- | --- |
| `weathered_building.glb` | `weathered_building.glb` | 3,500,840 | 5,792 | 16.0 x 11.0 x 15.0 |
| `neon_racoon_arcade.glb` | `neon_racoon_arcade.glb` | 3,285,480 | 5,982 | 12.0 x 7.2 x 10.2 |
| `hot_dog_stand.glb` | `hot_dog_stand.glb` | 3,530,076 | 3,424 | 4.0 x 2.44 x 3.09 |
| `neon_ticket_booth.glb` | `neon_boardwalk_ticket_booth.glb` | 1,948,550 | 3,452 | 3.0 x 3.17 x 3.12 |
| `arcade_console.glb` | `Meshy_AI_Forgotten_Arcade_Console_20261208_texture.glb` | 2,246,920 | 2,962 | 2.22 x 4.5 x 2.71 |

Commands (one at a time; five raw files in parallel run out of memory on 15 GB): `--target-tris` 6000 / 6000 / 3500 / 3500 / 3000, `--size` as in the table.

## Scale (GUESS, for the Art Director)

Meshy exports are about 2 units across. The two buildings are sized to read as a skyline above the stands; the hot dog stand and ticket booth are close to real kiosk size; the arcade cabinet is a giant 4.5 m display piece (a real one is about 1.8 m) so it shows above the crowd line.

## Notes

- Warm string-light bulbs on the hot dog stand and ticket booth are added in Godot (one MultiMesh of unshaded emissive spheres), not baked into the textures and not real lights.
- The three small props stand on a deck flush with the top stand tier so they show above the crowd; the two buildings are behind them on the ground.
