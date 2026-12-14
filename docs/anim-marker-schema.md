# Animation Marker Schema (`AnimMarker` / `AnimEventTable`)

Gameplay markers extend `data/players/anim_event_table.tres` (`AnimEventTable`) so player state handlers, tackle/catch checks, and momentum carry can read clip-phase timings from data instead of hard-coding frame counts in GDScript.

All marker data is format-agnostic and shared identically across **7v7** and **11v11** (no team-size assumptions).

## Resource Types

### `AnimMarker` (`scripts/player/anim_marker.gd`)

| Field | Type | Meaning |
|---|---|---|
| `clip` | `StringName` | Clip identifier (e.g. `&"juke_left"`, `&"juke_right"`, `&"spin_move"`, `&"catch_hands"`). |
| `kind` | `AnimMarker.Kind` | Gameplay marker category (see below). |
| `phase` | `float` (`0.0..1.0`) | Normalized clip phase where a point marker fires or a window begins. |
| `end_phase` | `float` (`0.0..1.0`) | Optional end phase. When `end_phase > phase`, defines a half-open window `[phase, end_phase)`. When `0.0` or equal to `phase`, the marker is a point marker at `phase`. |

### `AnimMarker.Kind`

| Enum Value | `kind_name()` | Gameplay Meaning |
|---|---|---|
| `MOMENTUM_END` | `&"momentum_end"` | Point where carried entry momentum hands back to driven movement. |
| `CONTACT` | `&"contact"` | Point (or short window) where a catch hand-meet, stiff-arm, or tackle impact lands. |
| `UNTOUCHABLE` | `&"untouchable"` | Half-open window where evasion i-frames suppress standard tackle wraps. |
| `RECOVERY` | `&"recovery"` | Half-open recovery window after the active portion of a move or whiff. |
| `CANCEL` | `&"cancel"` | Half-open window where the move may be cancelled into another action or locomotion. |

## Point vs. Window Semantics

- **Point marker** (`end_phase <= phase`, typically `0.0`):
  - `is_window()` returns `false` and `is_active_at(t)` returns `false`.
  - Detected via `AnimEventTable.crossed_markers(clip, from_phase, to_phase)` using the half-open interval `(from_phase, to_phase]`, so a marker fires once when crossed (and a marker at `phase == 0.0` fires when `from_phase < 0.0` and `to_phase >= 0.0`).
- **Window marker** (`end_phase > phase`):
  - `is_window()` returns `true`.
  - `is_active_at(t)` and `AnimEventTable.has_active_marker(clip, kind, phase)` use the half-open interval `[phase, end_phase)` (`phase` inclusive, `end_phase` exclusive).

## `AnimEventTable` Query API (`scripts/player/anim_event_table.gd`)

- `markers_for(clip: StringName) -> Array[AnimMarker]` — returns all markers for `clip` in table order (lazily indexed, shared read-only array).
- `markers_of_kind(clip: StringName, kind: AnimMarker.Kind) -> Array[AnimMarker]` — filters `markers_for(clip)` by `kind`.
- `first_marker_phase(clip: StringName, kind: AnimMarker.Kind) -> float` — returns the smallest `phase` among matching markers, or `-1.0` if none exist.
- `has_active_marker(clip: StringName, kind: AnimMarker.Kind, phase: float) -> bool` — true if any matching marker's `[phase, end_phase)` window contains `phase`.
- `crossed_markers(clip: StringName, from_phase: float, to_phase: float) -> Array[AnimMarker]` — returns markers whose `phase` lies in `(from_phase, to_phase]` for non-looping clip playback (empty when `to_phase <= from_phase`).

## Validation Rules (`AnimEventTable.validate()`)

`validate()` rejects:
- `null` entries in `markers` (`"empty marker slot"`)
- Empty `clip` (`"marker without clip"`)
- `phase` or `end_phase` outside `[0.0, 1.0]`
- `end_phase > 0.0` with `end_phase < phase` (`"marker on <clip> has end_phase before phase"`)

## Adding Markers to `data/players/anim_event_table.tres`

1. Add an `[sub_resource type="Resource" id="Mrk_..."]` block referencing `ExtResource("4_mrk")` (`scripts/player/anim_marker.gd`).
2. Set `clip`, `kind` (`0` = `MOMENTUM_END`, `1` = `CONTACT`, `2` = `UNTOUCHABLE`, `3` = `RECOVERY`, `4` = `CANCEL`), `phase`, and `end_phase`.
3. Append `SubResource("Mrk_...")` to `markers = Array[ExtResource("4_mrk")]([...])` on `[resource]`.
4. Run `tests/scripts/player/anim_event_test.gd` to confirm `TABLE.validate()` passes.
