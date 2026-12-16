class_name AudioTuning
extends Resource
## Feel numbers for AudioService, kept in data/audio/audio_tuning.tres.

## How far the Music bus drops while an announcer line plays, in decibels
## (a negative number). Placeholder until the Audio Designer mixes it.
@export var duck_db: float = -12.0
## How far the Crowd bus drops while an announcer line plays, in decibels (a
## negative number), so the crowd bed sits under the line. 0 means no duck.
@export var crowd_duck_db: float = -6.0
## Seconds for the music and crowd to reach the ducked level when a line starts.
@export var duck_fade_in: float = 0.15
## Seconds for the music and crowd to come back after the last queued line ends.
@export var duck_fade_out: float = 0.5
## Whether MatchAnnouncer plays its callouts at all. The shipped data turns it
## off: the announcer is cut for now (Tim, 2026-12-15) and the lines in
## assets/audio/announcer/ are organ-riff placeholders.
@export var announcer_enabled: bool = true
## Most lines waiting in the announcer queue; a new line over this is dropped.
@export var max_queued_lines: int = 8
## Least seconds between two callouts of the same announcer line id
## (MatchAnnouncer). Different ids never block each other.
@export_range(0.0, 60.0) var callout_cooldown_sec: float = 8.0
## Least seconds between two block pops from MatchSfx (#247), so the five or six
## blocks that start at the snap are one soft pop, not a burst.
@export_range(0.0, 5.0) var block_hit_cooldown_sec: float = 0.25
## Least seconds between two plays of the same move or wall cue from MatchSfx
## (juke, spin, dive, hurdle, wall jump, fence bounce, move-beat tackle).
@export_range(0.0, 5.0) var move_cue_cooldown_sec: float = 0.12
## Least seconds between two plays of the same contact cue (stumble, whiff) from
## MatchSfx (#471), so a pile-up of grabs is not a burst. A guess for the Audio Designer.
@export_range(0.0, 5.0) var contact_cue_cooldown_sec: float = 0.15

## Least seconds between two footstep cues from MatchSfx (#550), over every runner on
## the field, so fourteen sets of cleats are a soft patter and not a rattle. A guess.
@export_range(0.0, 5.0) var footstep_cooldown_sec: float = 0.09
## Least seconds between two landing or wall-touch cues (#550). A guess.
@export_range(0.0, 5.0) var impact_cue_cooldown_sec: float = 0.1

## Crowd reactions (MatchCrowd, issue #249). First guesses for the Audio Designer.
## Least seconds between two plays of the same reaction (cheer, gasp, boo).
@export_range(0.0, 60.0) var crowd_reaction_cooldown_sec: float = 4.0
## Seconds after any reaction in which a reaction of equal or lower priority is
## dropped, so one moment (a touchdown that is also a first down) is one sound.
@export_range(0.0, 10.0) var crowd_reaction_gap_sec: float = 1.5
## How far the crowd bed rises on a score, and on another big play, in dB (0 or
## more). The swell is added to the bed only, so the announcer duck still applies.
@export_range(0.0, 12.0) var crowd_swell_score_db: float = 4.0
@export_range(0.0, 12.0) var crowd_swell_big_play_db: float = 2.5
## Seconds to rise, to stay at the top, and to settle back.
@export_range(0.0, 5.0) var crowd_swell_attack_sec: float = 0.25
@export_range(0.0, 10.0) var crowd_swell_hold_sec: float = 1.0
@export_range(0.0, 10.0) var crowd_swell_release_sec: float = 2.0

## Big-hit duck (#250, GUESSES for the Audio Designer): a HEAVY or MONSTER hit briefly
## pushes the Music and Crowd buses down so the thump reads. One entry per HitTier
## (LIGHT, SOLID, HEAVY, MONSTER); depths in dB (0 or less, 0 = no duck).
@export var hit_duck_music_db: PackedFloat32Array = [0.0, 0.0, -3.0, -6.0]
@export var hit_duck_crowd_db: PackedFloat32Array = [0.0, 0.0, -5.0, -9.0]
## Seconds to drop, to hold the dip, per tier, and to come back.
@export_range(0.0, 1.0) var hit_duck_attack_sec: float = 0.02
@export var hit_duck_hold_sec: PackedFloat32Array = [0.0, 0.0, 0.12, 0.3]
@export_range(0.0, 3.0) var hit_duck_release_sec: float = 0.6
