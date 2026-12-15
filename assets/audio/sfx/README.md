# Match sound effects

The SFX set for the match, rebuilt for issue #250 (the Haymaker arcade feel
push, tracked by #782). Every file in this folder is **synthesized by a
deterministic script in `tools/audio/`** — layered DSP (noise bursts,
pitch-gliding thumps, inharmonic plate partials, moving-band whooshes,
formant-shaped crowd layers), not sine-wave placeholders. There are no
recordings, third-party samples, AI audio services or reference-game sounds:
the licence for all 38 files is **original work, CC0 (own work)**. 35 cues
(34 rebuilt placeholders plus the new `turbo`) come from
`tools/audio/gen_real_sfx.py`; the `ui_focus`, `ui_confirm` and `ui_cancel`
metal sounds come from `tools/audio/gen_ui_sfx.py` and were shipped by the
Molten Steel UI work (#794, PR #806) — this PR adopts them instead of
overwriting merged main with a second set of the same three cues. Per-cue
direction ("prompt"), tool, seed and chosen output are logged in
`art/prompts/audio/<cue>.md` for the Steam AI disclosure. Rebuild the 35
#250 cues with:

    python3 tools/audio/gen_real_sfx.py

The output is deterministic (each cue has its own fixed seed), so a rebuild is
byte-identical. Mono, 16-bit WAV: the #250 set is 44100 Hz (up from the
placeholders' 22050 Hz so the steel-plate clicks and the whistle keep their
top end); the three adopted #806 UI cues stay at their shipped 22050 Hz.
1.90 MB in total (budget: 5 MB in `tests/audio/sfx_test.gd`), every one-shot
under 2 s except the loop bed. Peaks respect the #227 guard test: between
-14 dBFS and -6 dBFS by design role — the big hits, whistle, catch, snap, wall
slam and score sting sit at the -6 dBFS ceiling, and the cues that fire in
bursts (moves, footsteps, reactions, turbo) sit under -10 dBFS. The mix
balance lives in the cue levels in `data/audio/sfx_catalog.tres`, under the
Master limiter (`default_bus_layout.tres`, ceiling -1 dB, decision 0015).

Cues are listed in `data/audio/sfx_catalog.tres` (`SfxCatalog`) and played by
`AudioService.play_sfx()` / `start_loop()`. `MatchSfx` (`scripts/audio/match_sfx.gd`,
added to the match scene) maps game events to cues and only listens; it changes
no gameplay. The mapping uses existing signals, so `events.gd` is untouched.

## Match cues

| Cue | File | Plays when | Source signal | Bus | Source and licence |
| --- | --- | --- | --- | --- | --- |
| `whistle` | `whistle.wav` | The play is dead | `Events.match_phase_changed` into WHISTLE | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `snap` | `snap.wav` | The ball is snapped | `match_phase_changed` into LIVE from PRE_SNAP | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `throw` | `throw.wav` | A pass or throw-away leaves the QB | `Ball.thrown`, `Ball.thrown_away` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `catch` | `catch.wav` | A catch, wall catch, interception or lateral catch | `Ball.caught`, `wall_caught`, `intercepted`, `lateral_caught` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `tackle_light` | `tackle_light.wav` | A LIGHT hit: a tap wrap (#471) | `Tackle.hit_landed` (tier LIGHT) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `tackle` | `tackle.wav` | A SOLID hit: the middle tier of a wrap or big hit; also a wall pin's down | `Tackle.hit_landed` (tier SOLID), `Tackle.carrier_down` (WALL_PIN) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `big_hit` | `big_hit.wav` | A HEAVY hit (#471) | `Tackle.hit_landed` (tier HEAVY) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `big_hit_monster` | `big_hit_monster.wav` | A MONSTER hit: the haymaker (#471) | `Tackle.hit_landed` (tier MONSTER) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `hit_thud` | `hit_thud.wav` | Sub-bass layer under a MONSTER hit (#471) | `Tackle.hit_landed` (tier MONSTER), with `big_hit_monster` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `wall_hit` | `wall_hit.wav` | Carrier pinned against a wall | `Tackle.wall_pinned` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `score_sting` | `score_sting.wav` | Any score (TD, try, safety) | `Events.match_scored` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `fumble` | `fumble.wav` | The ball comes loose (forced fumble or a drop) | `Ball.fumbled` (`Tackle.forced_fumble` makes the match call `ball.fumble()`, so this is the one fumble sound) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `incomplete` | `incomplete.wav` | A pass hits the ground or is thrown away | `Ball.incomplete` (a throw-away plays `throw`, then this) | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `lateral` | `lateral.wav` | A lateral leaves the carrier | `Ball.lateraled` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `block_hit` | `block_hit.wav` | A blocker engages a rusher: a soft pad pop | `Blocking.block_engaged`, at most one per `block_hit_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `move_beat` | `move_beat.wav` | A carrier move beats a tackle | `Tackle.move_beat_tackle` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `juke` | `juke.wav` | A juke starts | `PlayerController.juked` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `spin` | `spin.wav` | A spin starts | `PlayerController.spun` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `dive` | `dive.wav` | A dive starts | `PlayerController.dove` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `hurdle` | `hurdle.wav` | A hurdle starts | `PlayerController.hurdled` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `wall_jump` | `wall_jump.wav` | A wall jump kicks off | `PlayerController.wall_jumped` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `fence_bounce` | `fence_bounce.wav` | A player bounces off a chain-link fence | `PlayerController.fence_bounced` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `stumble` | `stumble.wav` | A tackler stumbles the carrier but does not down him (#471) | `Tackle.tackle_resolved` (STUMBLE), limited by `contact_cue_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `tackle_whiff` | `tackle_whiff.wav` | A tackle misses (BROKEN_TACKLE) with no carrier move involved (#471); a move beat plays `move_beat` instead | `Tackle.tackle_resolved` (BROKEN_TACKLE), limited by `contact_cue_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `turbo` | `turbo.wav` | Turbo starts on a runner (new in #250) | polled by `MatchSfx` from `body.is_turbo_active()`, limited by `move_cue_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `footstep_turf` | `footstep_turf.wav` | A foot plants: rows of the animation event table (#550) keyed to the Jog and Sprint clips | `PlayerVisual.anim_event`, at most one per `footstep_cooldown_sec` over all runners | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `land_turf` | `land_turf.wav` | A runner touches down after being airborne | `PlayerVisual.anim_event` (trigger `land`), `impact_cue_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |
| `wall_touch` | `wall_touch.wav` | A wall run or wall catch begins | `PlayerVisual.anim_event` (trigger `wall_touch`), `impact_cue_cooldown_sec` | SFX | `gen_real_sfx.py`, CC0 (own work) |

## Crowd (Crowd bus)

| Cue | File | Plays when | Source and licence |
| --- | --- | --- | --- |
| `crowd_bed` | `crowd_bed.wav` | Loops from the first play call to the end of the game (`match_phase_changed` PLAY_CALL start, GAME_END stop) | `gen_real_sfx.py`, CC0 (own work) |
| `crowd_cheer` | `crowd_cheer.wav` | Touchdown, wall catch, first down (`MatchCrowd`) | `gen_real_sfx.py`, CC0 (own work) |
| `crowd_gasp` | `crowd_gasp.wav` | Interception (not against the human team), forced fumble, big hit, sack (`MatchCrowd`) | `gen_real_sfx.py`, CC0 (own work) |
| `crowd_boo` | `crowd_boo.wav` | The human team is intercepted (`MatchCrowd`) | `gen_real_sfx.py`, CC0 (own work) |

The bed is 5.0 s and crossfade-looped: the script generates 5.4 s and blends the
head against the extra continuation material, so `AudioService`'s
`LOOP_FORWARD` wrap is seamless. `MatchCrowd` still swells the bed on scores
and big plays (`crowd_swell_*` in `data/audio/audio_tuning.tres`).

## UI cues (UI bus)

| Cue | File | Plays when | Source and licence |
| --- | --- | --- | --- |
| `ui_focus` | `ui_focus.wav` | Focus moves anywhere in the UI (the `UiFx` autoload plays it project-wide): a short metal clank | `gen_ui_sfx.py` (#794, #806), CC0 (own work) |
| `ui_confirm` | `ui_confirm.wav` | The player presses a menu button or picks a play: a heavy slam with a hiss | `gen_ui_sfx.py` (#794, #806), CC0 (own work) |
| `ui_cancel` | `ui_cancel.wav` | The player backs out of a menu or the audible strip: a low clunk | `gen_ui_sfx.py` (#794, #806), CC0 (own work) |
| `audible_chime` | `audible_chime.wav` | The player changes the pre-snap call or flips a play | `gen_real_sfx.py`, CC0 (own work) |
| `play_clock_tick` | `play_clock_tick.wav` | The play clock reaches each displayed second from 5 to 1 | `gen_real_sfx.py`, CC0 (own work) |
| `yeet_cash_in` | `yeet_cash_in.wav` | `Events.yeet_meter_activated` fires | `gen_real_sfx.py`, CC0 (own work) |

All six are steel-plate sounds, matching the Molten Steel UI look: short
inharmonic partial stacks like a struck plate. The focus clank, confirm slam
and cancel clunk are #806's, built from steel-plate partials and seeded noise
by `gen_ui_sfx.py`; this PR keeps them rather than shipping a second set of
the same three cues. The audible chime (two plates an interval apart), the
play-clock tick (a dry high plate, all attack and no tail) and the Yeet
cash-in (a plate cascade over a sub drop with a rising shimmer) are #250
rebuilds by `gen_real_sfx.py`.

## Turbo (#250)

`turbo.wav` is a rising whoosh (band climbing 260 Hz to 2.5 kHz, faint low
takeoff) that plays when a runner's turbo turns active. `PlayerController` has
no turbo-started signal, so `MatchSfx` polls the bound bodies' `is_turbo_active()`
each frame — the same read the HUD's `ControlRing` does — and cues the
transition. The human body has its own cooldown slot (`move_cue_cooldown_sec`);
all AI bodies share one, so a whole field of sprinting AI is at most one whoosh
per cooldown. Both the polling and the level (-9 dB) are first guesses for
follow-up tuning after a playtest.

## Volume and ducking

The Options UI volume slider drives the UI bus through `AudioService`. Master,
SFX and Crowd levels use the same settings store. The Music **and Crowd** buses
duck under an announcer line while it plays (`duck_db` / `crowd_duck_db` in
`data/audio/audio_tuning.tres`); the duck adds on top of the sliders. SFX and
UI are not ducked. The Master limiter (decision 0015) stays the safety net for
overlapping voices.

The cue levels in `sfx_catalog.tres` are unchanged from #227/#471 except for
the new `turbo` (-9 dB); the new files are hotter than the placeholders they
replaced (peaks -6 dBFS vs about -12 to -8 dBFS), which lifts the whole set by
2-6 dB toward the arcade-loud target while the guard test keeps the ceiling.

## Not wired yet (no event exists, no gameplay edits allowed here)

Stiff arm and truck (`PlayerController.stiff_armed` / `trucked` exist, not
mapped yet), swat, wall run and wall catch starts.

## Sounds that still want real recordings (Tim's Reaper list)

These synthesized versions hold the line, but real foley would land better —
roughly in priority order:

1. **`whistle`** — a real pea whistle carries the "play is dead" moment better
   than any synthesis. One hard blast, dry, 0.5-1 s.
2. **`crowd_bed`** (and the three reactions) — a real street-lot crowd loop.
   6-10 s would let the loop breathe even more; seamless or we crossfade it.
3. **`big_hit` / `big_hit_monster` / `tackle`** — real pad hits layered over
   the sub layers. Record the pad slap and crunch close and dry; keep the
   synthesized sub underneath.
4. **`catch` / `snap`** — real leather-on-gloves and a real snap pop.
5. **`fence_bounce`** — an actual chain-link panel hit recorded on site.

Drop a recording over the same filename and keep this table's licence column in
step (log it in `art/prompts/audio/<cue>.md` if any tool touches it). Anything
not CC0 still needs Tim's OK first (AGENTS.md).
