# Character model that follows a PlayerController (issue #124). Visual only:
# collision, tackles and the ball keep using the capsule shape. The controller
# already turns the whole body to face the move direction, so this node only
# drives the animations from speed and state.
#
# Animation: an AnimationTree with one blend space (Idle_A, Jog, Sprint by
# speed in m/s) feeding a time scale. The time scale matches the clip's stride
# to the real ground speed so planted feet do not slide. While airborne the
# time scale is 0 and the pose is held; a diving or downed player drops to idle.
# There are no jump or tackled clips yet (follow-up work), these are stand-ins.
#
# Run motion (issue #287): on top of the clips this node leans, banks, bobs and
# sways itself, about the hips, so runners are not stiff and upright. Only this
# node's transform moves, never the body's collision or facing. How much depends
# on the run style the player's archetype picks (RunStyleTuning in the tuning
# data): heavy, agile or balanced.
#
# Wall jump sequence (#259): with no clip yet, the model is posed in code. During
# a wall run it leans out from the wall with its feet on it and bobs with each
# quick wall step; on the wall jump it stretches up and settles (the spring).
#
# Throw pose (#263): when the ball starts a throw's windup for this body the model
# leans back and turns the shoulders away from the throwing hand (the dominant
# hand, #262), snaps forward as the ball is released and settles. A cancelled
# throw (a sack) drops the pose. Procedural for now, like the wall sequence.
#
# Action poses (#288): dive layout (horizontal lunge near the turf while
# CarrierMoves.State.DIVE is active), tackle / big-hit / dive-tackle lunges,
# strip-ball swipe, and brief carrier hit-react recoil on Tackle signals.
#
# Animation events (#550): footsteps, landings and wall touches are rows in
# data/players/anim_event_table.tres, keyed to the gait clip's phase (read through the
# stride-matched time scale) or to a state change. This node fires them as `anim_event`;
# MatchSfx plays their cue and TurfDust shows their particles. None fire in the air,
# while down or standing.
#
# Juke, spin, hurdle and stiff arm (#391) are CarrierMotion's: it poses the bones
# over the clips and hands this node the whole-body part.
class_name PlayerVisual
extends Node3D

## Active procedural action pose (#288).
## Style trick throws (#388): chosen from where the pass is going.
enum Trick { NONE, BEHIND_BACK, THROUGH_LEGS }

## A data event fired (#550): the table row, where it happened in the world and the
## runner's ground speed in m/s.
signal anim_event(event: AnimEvent, world_pos: Vector3, speed_mps: float)

enum Action { NONE, DIVE, TACKLE, BIG_HIT, DIVE_TACKLE, STRIP, HIT_REACT, BIG_HIT_REACT }

const DEFAULT_TUNING := preload("res://data/players/player_visual_tuning.tres")
const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_ANIM_EVENTS := preload("res://data/players/anim_event_table.tres")
const DEFAULT_FLAIR := preload("res://data/players/flair_tuning.tres")
const DEFAULT_FATIGUE := preload("res://data/players/fatigue_tuning.tres")
const DEFAULT_WALL_REACT := preload("res://data/players/wall_react_tuning.tres")
const DEFAULT_DROP := preload("res://data/players/qb_drop_tuning.tres")
const TACKLE_WRAP_DEFENDER_SCENE := preload("res://assets/animations/tackle_wrap_defender.glb")
const TACKLE_WRAP_CARRIER_SCENE := preload("res://assets/animations/tackle_wrap_carrier.glb")
const DEFAULT_STANCE := preload("res://data/players/stance_tuning.tres")
const DEFAULT_BONE_MIRROR_TABLE := preload("res://data/players/bone_mirror_table.tres")
const STANCE_THREE_POINT_SCENE := preload("res://assets/animations/stance_three_point.glb")
const STANCE_TWO_POINT_SCENE := preload("res://assets/animations/stance_two_point.glb")
const STANCE_UNDER_CENTER_SCENE := preload("res://assets/animations/stance_under_center.glb")
const STANCE_START_THREE_POINT_SCENE := preload("res://assets/animations/stance_start_three_point.glb")
const STANCE_START_TWO_POINT_SCENE := preload("res://assets/animations/stance_start_two_point.glb")
const QB_DROP_SET_SCENE := preload("res://assets/animations/qb_drop_set.glb")
const JUKE_LEFT_SCENE := preload("res://assets/animations/juke_left.glb")
const JUKE_RIGHT_SCENE := preload("res://assets/animations/juke_right.glb")
const SPIN_MOVE_SCENE := preload("res://assets/animations/spin_move.glb")
const QB_DROPBACK_SCENE := preload("res://assets/animations/qb_dropback.glb")
const QB_THROW_BULLET_SCENE := preload("res://assets/animations/qb_throw_bullet.glb")
const QB_THROW_PLANT_SCENE := preload("res://assets/animations/qb_throw_plant.glb")
const QB_THROW_LOB_SCENE := preload("res://assets/animations/qb_throw_lob.glb")
const QB_POCKET_SHUFFLE_RIGHT_SCENE := preload("res://assets/animations/qb_pocket_shuffle_right.glb")
const QB_POCKET_SHUFFLE_LEFT_SCENE := preload("res://assets/animations/qb_pocket_shuffle_left.glb")
const QB_POCKET_SET_SCENE := preload("res://assets/animations/qb_pocket_set.glb")
const QB_SCRAMBLE_RUN_SCENE := preload("res://assets/animations/qb_scramble_run.glb")
const BLOCK_ENGAGE_BLOCKER_SCENE := preload("res://assets/animations/block_engage_blocker.glb")
const BLOCK_PANCAKE_FINISH_SCENE := preload("res://assets/animations/block_pancake_finish.glb")
const BLOCK_ENGAGE_DEFENDER_SCENE := preload("res://assets/animations/block_engage_defender.glb")
const QB_POCKET_MOVE_SCENE := preload("res://assets/animations/qb_pocket_move.glb")
const HURDLE_SCENE := preload("res://assets/animations/hurdle.glb")
const STYLE_HURDLE_SCENE := preload("res://assets/animations/style_hurdle.glb")
const WALL_RUN_SCENE := preload("res://assets/animations/wall_run.glb")
const WALL_KICK_OFF_SCENE := preload("res://assets/animations/wall_kick_off.glb")
const WALL_BOUNCE_REACT_SCENE := preload("res://assets/animations/wall_bounce_react.glb")
const WALL_BOUNCE_REACT_RIGHT_SCENE := preload("res://assets/animations/wall_bounce_react_right.glb")
const FENCE_BOUNCE_REACT_SCENE := preload("res://assets/animations/fence_bounce_react.glb")
const FENCE_BOUNCE_REACT_RIGHT_SCENE := preload("res://assets/animations/fence_bounce_react_right.glb")
const KNOCKDOWN_FALL_SCENE := preload("res://assets/animations/knockdown_fall.glb")
const GET_UP_SCENE := preload("res://assets/animations/get_up.glb")
const TACKLE_BIG_HIT_DEFENDER_SCENE := preload("res://assets/animations/tackle_big_hit_defender.glb")
const TACKLE_BIG_HIT_CARRIER_SCENE := preload("res://assets/animations/tackle_big_hit_carrier.glb")
const TACKLE_DIVE_AIR_SCENE := preload("res://assets/animations/tackle_dive_air.glb")
const TACKLE_WHIFF_LAND_SCENE := preload("res://assets/animations/tackle_whiff_land.glb")
const BROKEN_TACKLE_STUMBLE_SCENE := preload("res://assets/animations/broken_tackle_stumble.glb")
const PLANT_CUT_LEFT_SCENE := preload("res://assets/animations/plant_cut_left.glb")
const PLANT_CUT_RIGHT_SCENE := preload("res://assets/animations/plant_cut_right.glb")
const RUN_START_SCENE := preload("res://assets/animations/run_start.glb")
const RUN_STOP_SCENE := preload("res://assets/animations/run_stop.glb")
const DEFAULT_UPPER_BODY := preload("res://data/players/upper_body_tuning.tres")
const DEFAULT_CATCH_REACH := preload("res://data/players/catch_reach_tuning.tres")
const DEFAULT_BALL_PLAY := preload("res://data/players/ball_play_tuning.tres")
const DEFAULT_TORSO_TWIST := preload("res://data/players/torso_twist_tuning.tres")
const DEFAULT_FOOT_LOCK := preload("res://data/players/foot_lock_tuning.tres")
const DEFAULT_YEET_FX := preload("res://data/players/yeet_fx_tuning.tres")
const IDLE := &"Idle_A"
const JOG := &"Jog"
const SPRINT := &"Sprint"
const TACKLE_WRAP_DEFENDER := &"tackle_wrap_defender"
const TACKLE_WRAP_CARRIER := &"tackle_wrap_carrier"
## The batch-2 three-point stance clip, as named in the player's animation library (#525).
const STANCE_THREE_POINT := &"stance_three_point"
## The other pre-snap stances (#730); StanceMotion's coded pose is their fallback.
const STANCE_TWO_POINT := &"stance_two_point"
const STANCE_UNDER_CENTER := &"stance_under_center"
## The clip that plays each stance kind.
const STANCE_CLIPS := {
	StanceTuning.THREE_POINT: {"clip": STANCE_THREE_POINT, "scene": STANCE_THREE_POINT_SCENE,
			"source": &"StanceThreePoint"},
	StanceTuning.TWO_POINT: {"clip": STANCE_TWO_POINT, "scene": STANCE_TWO_POINT_SCENE,
			"source": &"StanceTwoPoint"},
	StanceTuning.QB_SET: {"clip": STANCE_UNDER_CENTER, "scene": STANCE_UNDER_CENTER_SCENE,
			"source": &"StanceUnderCenter"},
	StanceTuning.CENTER: {"clip": SnapAirClips.CENTER_STANCE, "scene": CENTER_STANCE_SCENE,
			"source": &"CenterStance"},
	StanceTuning.QB_GUN: {"clip": SnapAirClips.QB_SHOTGUN_STANCE, "scene": QB_SHOTGUN_STANCE_SCENE,
			"source": &"QBShotgunStance"},
}
## The first two steps out of a three-point or two-point stance (#730). Frame 0 is the
## stance's own pose, so they replace the run start without a blend.
const STANCE_START_THREE_POINT := &"stance_start_three_point"
const STANCE_START_TWO_POINT := &"stance_start_two_point"
## How long after leaving a stance a standstill-to-run still starts from it, seconds.
const STANCE_START_WINDOW_S := 0.2
## The least share of the run that must be forward to start out of a stance (a
## backpedal from a two-point stance takes the ordinary run start).
const STANCE_START_FORWARD_DOT := 0.5
## The plant that ends a QB's drop in the set stance (#730).
const QB_DROP_SET := &"qb_drop_set"
## Batch-2 carrier move and QB dropback clips, as named in the player's library (#578).
const JUKE_LEFT := &"juke_left"
const JUKE_RIGHT := &"juke_right"
const SPIN_MOVE := &"spin_move"
const QB_DROPBACK := &"qb_dropback"
## The QB's throw clips (#704): the bullet and lob are full-body move clips from a
## set stance; the throw on the run and the option pitch are upper-body layer clips.
const QB_THROW_BULLET := &"qb_throw_bullet"
const QB_THROW_LOB := &"qb_throw_lob"
## The Style trick throws (#745): full-body clips from the set stance, like the bullet.
const QB_THROW_BEHIND_BACK := &"qb_throw_behind_back"
const QB_THROW_THROUGH_LEGS := &"qb_throw_through_legs"
## The throw clips that play through the `move` transition (the layer's throw on the run
## and the pitch are not).
const THROW_MOVE_CLIPS: Array[StringName] = [QB_THROW_BULLET, QB_THROW_LOB, QB_THROW_BEHIND_BACK,
		QB_THROW_THROUGH_LEGS]
const QB_THROW_ON_RUN := &"qb_throw_on_run"
## Legs of a throw on the run with a plant (#704); the upper-body clip plays over it.
const QB_THROW_PLANT := &"qb_throw_plant"
const QB_PITCH_LATERAL := &"qb_pitch_lateral"
## The pocket shuffle (#704): sideways in the pocket, square to the line, ball high.
const QB_POCKET_SHUFFLE_RIGHT := &"qb_pocket_shuffle_right"
const QB_POCKET_SHUFFLE_LEFT := &"qb_pocket_shuffle_left"
## Set in the pocket (#704): the throws' side-on stance, bouncing on the toes.
const QB_POCKET_SET := &"qb_pocket_set"
## A scramble behind the line (#704): the run with the ball kept high, ready.
const QB_SCRAMBLE_RUN := &"qb_scramble_run"
## #704: moving in the pocket without turbo: tall, short steps, ball by the ear.
const QB_POCKET_MOVE := &"qb_pocket_move"
## When the ball leaves the hand in each throw clip, seconds (frames 5, 7, 8 and 4
## at 30 fps; assets/animations/moves_qb.md).
const THROW_CLIP_RELEASE_S := {
	QB_THROW_BULLET: 5.0 / 30.0,
	QB_THROW_LOB: 7.0 / 30.0,
	QB_THROW_ON_RUN: 8.0 / 30.0,
	QB_THROW_PLANT: 8.0 / 30.0,
	QB_PITCH_LATERAL: 4.0 / 30.0,
	QB_THROW_BEHIND_BACK: 10.0 / 30.0,
	QB_THROW_THROUGH_LEGS: 9.0 / 30.0,
}
## The last stretch of a throw clip before its release, seconds, always plays at its
## own speed so the arm whips through; a longer windup slows only the lift before it.
const THROW_CLIP_WHIP_S := 0.1
## Where the pitch clip starts when the ball is already gone (laterals have no
## windup): two frames before its release, so the arm still swings through.
const PITCH_CLIP_START_S := 2.0 / 30.0
## Where a dive that connected stops in tackle_whiff_land: frame 7, the slide stops
## with his chest on the turf (moves_tackles.md).
const DIVE_LAND_HOLD_S := 7.0 / 30.0
## The same for the grabbed pitch (Haymaker), released on frame 9.
const PITCH_GRABBED_START_S := 7.0 / 30.0
## Batch-1 hurdle, wall and ground clips (#517). The wall clips have the wall on the
## character's left; the `_right` copies are mirrored at load for a wall on the right
## (the ball then rides in the left arm, whichever hand the carrier favours).
const HURDLE := &"hurdle"
## The Style (Ctrl + jump) reverse hurdle: turns the back to the tackler and keeps spinning at a steady rate
## through the landing (a pivot over the left foot) to face upfield. The turn is in the clip, not in CarrierMotion.
const STYLE_HURDLE := &"style_hurdle"
const WALL_RUN := &"wall_run"
const WALL_RUN_RIGHT := &"wall_run_right"
const WALL_KICK_OFF := &"wall_kick_off"
const WALL_KICK_OFF_RIGHT := &"wall_kick_off_right"
## Batch-11 wall and fence bounce reactions (#756). Authored for a wall on the
## left; WallBounceClip picks the side and handedness.
const WALL_BOUNCE_REACT := WallBounceClip.WALL
const WALL_BOUNCE_REACT_RIGHT := WallBounceClip.WALL_RIGHT
const FENCE_BOUNCE_REACT := WallBounceClip.FENCE
const FENCE_BOUNCE_REACT_RIGHT := WallBounceClip.FENCE_RIGHT
const KNOCKDOWN_FALL := &"knockdown_fall"
const GET_UP := &"get_up"
## Batch-2 tackle clips (#634). The big-hit pair is played by TackleMotion through the
## tree's `tackle` transition; the dive, whiff landing and stumble through `move`.
const TACKLE_BIG_HIT_DEFENDER := &"tackle_big_hit_defender"
const TACKLE_BIG_HIT_CARRIER := &"tackle_big_hit_carrier"
const TACKLE_DIVE_AIR := &"tackle_dive_air"
const TACKLE_WHIFF_LAND := &"tackle_whiff_land"
const BROKEN_TACKLE_STUMBLE := &"broken_tackle_stumble"
## Batch-3 locomotion clips (#630): sharp cuts, the start from standing and the stop.
const PLANT_CUT_LEFT := &"plant_cut_left"
const PLANT_CUT_RIGHT := &"plant_cut_right"
const RUN_START := &"run_start"
const RUN_STOP := &"run_stop"
## Batch-2 contact clips (#737). Their files are looked up by path when the model is built,
## so a clip that is not in assets/animations/ yet is just missing and its coded pose
## (dive_pose, strip_pose, hit_react_pose, shed_pose, the forward knockdown) stays.
const CARRIER_DIVE := &"carrier_dive"
const STRIP_SWIPE := &"strip_swipe"
const HIT_REACT_CLIP := &"hit_react"
const BIG_HIT_REACT_CLIP := &"big_hit_react"
## Grab, break free and throw (Haymaker, batch 14, moves_haymaker.md). The grab pair
## loops while the grab is on; the break-free pair plays once when the carrier escapes.
## The throw pair belongs to TackleMotion (it owns the downed carrier).
const GRAB_STRUGGLE_CARRIER := &"grab_struggle_carrier"
const GRAB_HOLD_DEFENDER := &"grab_hold_defender"
const BREAK_FREE_CARRIER := &"break_free_carrier"
const BREAK_FREE_DEFENDER := &"break_free_defender"
## The press jam at the line (PressJam): both play once from the snap; the defender's hands
## land on frame 5.
const PRESS_JAM_DEFENDER := &"press_jam_defender"
const PRESS_JAM_RECEIVER := &"press_jam_receiver"
const THROW_PLAYER_DEFENDER := TackleMotion.CLIP_THROW_DEFENDER
const THROWN_PLAYER_CARRIER := TackleMotion.CLIP_THROWN_CARRIER
## The pitch a grabbed carrier flicks out (upper body), to his right or his left.
const PITCH_LATERAL_GRABBED := &"pitch_lateral_grabbed"
const PITCH_LATERAL_GRABBED_LEFT := &"pitch_lateral_grabbed_left"
const HURDLED_FALL := &"hurdled_fall"
const GET_UP_PRONE := &"get_up_prone"
const SHED_SWIM := &"shed_swim"
const SHED_SWIM_LEFT := &"shed_swim_left"
const SHED_RIP := &"shed_rip"
const SHED_RIP_LEFT := &"shed_rip_left"
const SHED_POWER := &"shed_power"
## Batch-5 style clips (#745), looked up by path like the batch-2 ones: a file that is not
## in assets/animations/ is a missing clip and its coded pose stays. The style runs loop
## while FlairPose's style run is on (index = FlairPose.StyleRun); the jarred fumble plays
## on a FUMBLE outcome. The style hurdle (backwards over the defender) stays coded here.
const STYLE_RUN_THROUGH_LEGS := &"style_run_through_legs"
const STYLE_RUN_BACKWARDS := &"style_run_backwards"
const STYLE_RUN_DANCE := &"style_run_dance"
const STYLE_RUN_CLIPS: Array[StringName] = [STYLE_RUN_THROUGH_LEGS, STYLE_RUN_BACKWARDS, STYLE_RUN_DANCE]
## The upper-layer stiff arm that tosses the defender (UpperBodyLayer.CLIPS).
const STYLE_STIFF_ARM := &"style_stiff_arm"
const FUMBLE_JARRED := &"fumble_jarred"
## Batch-3 celebration and taunt clips (#738). The three touchdowns and the high
## step drive the whole body; the chest thump and the ball spin play on the upper
## layer. Like #737's, their files are looked up by path, so a clip that is not in
## assets/animations/ yet is just missing and its coded FlairPose pose stays.
const CELEBRATE_SPIKE := &"celebrate_spike"
const CELEBRATE_BACKFLIP := &"celebrate_backflip"
const CELEBRATE_ARCADE_POSE := &"celebrate_arcade_pose"
const TAUNT_HIGH_STEP := &"taunt_high_step"
## The two upper-layer taunts (#738), started by _on_taunted() for the taunt's
## length and stopped when the taunt cancels or ends.
const TAUNT_CHEST_THUMP_CLIP := &"taunt_chest_thump"
const TAUNT_BALL_SPIN_CLIP := &"taunt_ball_spin"
const TAUNT_UPPER_CLIPS: Array[StringName] = [TAUNT_CHEST_THUMP_CLIP, TAUNT_BALL_SPIN_CLIP]
## Dead-ball and match-end clips (issue #758, batch 13). Full-body loops played
## from the match phase: whistle_tired at a tired WHISTLE hold, game_win_cheer
## and game_loss_dejected at GAME_END. The decisions live in DeadBallClips;
## Idle_A stays the fallback when a clip file is missing. ball_hand: true keeps
## the ball arm right for a left-handed carrier through the runtime mirror.
const WHISTLE_TIRED := DeadBallClips.WHISTLE_TIRED
const GAME_WIN_CHEER := DeadBallClips.GAME_WIN_CHEER
const GAME_LOSS_DEJECTED := DeadBallClips.GAME_LOSS_DEJECTED
const DEAD_BALL_CLIPS: Array[StringName] = DeadBallClips.CLIPS
## Where the airborne part of big_hit_react ends and the landing starts, as a share of the
## clip: a bounce (no airtime) starts there instead of at frame 0 (0.18 s of 0.38 s).
## Layer clips the carrier's hit_react may replace; any other (a throw, a pitch, a
## catch) keeps the arms.
const HIT_REACT_YIELDS_TO: Array[StringName] = [&"stiff_arm", &"style_stiff_arm", &"ball_switch_hands",
		&"hit_react"]
## The lockup (#231): the blocker punching on a wide base, and the defender he holds
## up driving into him. They loop while Blocking holds the pair.
const BLOCK_ENGAGE_BLOCKER := &"block_engage_blocker"
## The blocker driving a pancaked defender into the ground (PR 717).
const BLOCK_PANCAKE_FINISH := &"block_pancake_finish"
const BLOCK_ENGAGE_DEFENDER := &"block_engage_defender"
## Each entry is one input of the tree's `move` transition, in this order after
## `locomotion`. "ball_hand" clips carry the ball in the right hand and are mirrored for a
## left-handed carrier (one with an "opposite" plays that clip's source, mirrored, so a
## left cut stays a left cut). "side_mirror" clips are the mirrored copy of a clip authored
## for the left side (a wall on the left, a blocker's left shoulder): they are always mirrored
## at load, never by handedness. An entry with a "path" instead of a "scene" is loaded by
## path and is simply missing while the file is (#737).
const MOVE_CLIPS := {
	JUKE_LEFT: {"scene": JUKE_LEFT_SCENE, "source": &"JukeLeft", "loop": false, "ball_hand": true,
			"opposite": JUKE_RIGHT},
	JUKE_RIGHT: {"scene": JUKE_RIGHT_SCENE, "source": &"JukeRight", "loop": false, "ball_hand": true,
			"opposite": JUKE_LEFT},
	SPIN_MOVE: {"scene": SPIN_MOVE_SCENE, "source": &"SpinMove", "loop": false, "ball_hand": true},
	QB_DROPBACK: {"scene": QB_DROPBACK_SCENE, "source": &"QBDropback", "loop": true},
	QB_THROW_BULLET: {"scene": QB_THROW_BULLET_SCENE, "source": &"QBThrowBullet", "loop": false,
			"ball_hand": true},
	QB_THROW_LOB: {"scene": QB_THROW_LOB_SCENE, "source": &"QBThrowLob", "loop": false,
			"ball_hand": true},
	QB_THROW_PLANT: {"scene": QB_THROW_PLANT_SCENE, "source": &"QBThrowPlant", "loop": false,
			"ball_hand": true},
	QB_POCKET_SHUFFLE_RIGHT: {"scene": QB_POCKET_SHUFFLE_RIGHT_SCENE, "source": &"QBPocketShuffleRight",
			"loop": true, "ball_hand": true, "opposite": QB_POCKET_SHUFFLE_LEFT},
	QB_POCKET_SHUFFLE_LEFT: {"scene": QB_POCKET_SHUFFLE_LEFT_SCENE, "source": &"QBPocketShuffleLeft",
			"loop": true, "ball_hand": true, "opposite": QB_POCKET_SHUFFLE_RIGHT},
	QB_POCKET_SET: {"scene": QB_POCKET_SET_SCENE, "source": &"QBPocketSet", "loop": true,
			"ball_hand": true},
	QB_SCRAMBLE_RUN: {"scene": QB_SCRAMBLE_RUN_SCENE, "source": &"QBScrambleRun", "loop": true,
			"ball_hand": true},
	QB_POCKET_MOVE: {"scene": QB_POCKET_MOVE_SCENE, "source": &"QBPocketMove", "loop": true,
			"ball_hand": true},
	HURDLE: {"scene": HURDLE_SCENE, "source": &"Hurdle", "loop": false, "ball_hand": true},
	STYLE_HURDLE: {"scene": STYLE_HURDLE_SCENE, "source": &"StyleHurdle", "loop": false,
			"ball_hand": true},
	WALL_RUN: {"scene": WALL_RUN_SCENE, "source": &"WallRun", "loop": true},
	WALL_RUN_RIGHT: {"scene": WALL_RUN_SCENE, "source": &"WallRun", "loop": true, "side_mirror": true},
	WALL_KICK_OFF: {"scene": WALL_KICK_OFF_SCENE, "source": &"WallKickOff", "loop": false},
	WALL_KICK_OFF_RIGHT: {"scene": WALL_KICK_OFF_SCENE, "source": &"WallKickOff", "loop": false, "side_mirror": true},
	WALL_BOUNCE_REACT: {"scene": WALL_BOUNCE_REACT_SCENE, "source": &"WallBounceReact", "loop": false,
			"ball_hand": true},
	WALL_BOUNCE_REACT_RIGHT: {"scene": WALL_BOUNCE_REACT_RIGHT_SCENE, "source": &"WallBounceReactRight",
			"loop": false, "ball_hand": true},
	FENCE_BOUNCE_REACT: {"scene": FENCE_BOUNCE_REACT_SCENE, "source": &"FenceBounceReact",
			"loop": false, "ball_hand": true},
	FENCE_BOUNCE_REACT_RIGHT: {"scene": FENCE_BOUNCE_REACT_RIGHT_SCENE, "source": &"FenceBounceReactRight",
			"loop": false, "ball_hand": true},
	KNOCKDOWN_FALL: {"scene": KNOCKDOWN_FALL_SCENE, "source": &"KnockdownFall", "loop": false,
			"ball_hand": true},
	GET_UP: {"scene": GET_UP_SCENE, "source": &"GetUp", "loop": false, "ball_hand": true},
	TACKLE_DIVE_AIR: {"scene": TACKLE_DIVE_AIR_SCENE, "source": &"TackleDiveAir", "loop": true},
	TACKLE_WHIFF_LAND: {"scene": TACKLE_WHIFF_LAND_SCENE, "source": &"TackleWhiffLand", "loop": false},
	BROKEN_TACKLE_STUMBLE: {"scene": BROKEN_TACKLE_STUMBLE_SCENE, "source": &"BrokenTackleStumble",
			"loop": false, "ball_hand": true},
	PLANT_CUT_LEFT: {"scene": PLANT_CUT_LEFT_SCENE, "source": &"PlantCutLeft", "loop": false,
			"ball_hand": true, "opposite": PLANT_CUT_RIGHT},
	PLANT_CUT_RIGHT: {"scene": PLANT_CUT_RIGHT_SCENE, "source": &"PlantCutRight", "loop": false,
			"ball_hand": true, "opposite": PLANT_CUT_LEFT},
	RUN_START: {"scene": RUN_START_SCENE, "source": &"RunStart", "loop": false, "ball_hand": true},
	RUN_STOP: {"scene": RUN_STOP_SCENE, "source": &"RunStop", "loop": false, "ball_hand": true},
	STANCE_START_THREE_POINT: {"scene": STANCE_START_THREE_POINT_SCENE,
			"source": &"StanceStartThreePoint", "loop": false},
	STANCE_START_TWO_POINT: {"scene": STANCE_START_TWO_POINT_SCENE,
			"source": &"StanceStartTwoPoint", "loop": false},
	QB_DROP_SET: {"scene": QB_DROP_SET_SCENE, "source": &"QBDropSet", "loop": false, "ball_hand": true},
	BLOCK_ENGAGE_BLOCKER: {"scene": BLOCK_ENGAGE_BLOCKER_SCENE, "source": &"BlockEngageBlocker", "loop": true},
	BLOCK_PANCAKE_FINISH: {"scene": BLOCK_PANCAKE_FINISH_SCENE, "source": &"BlockPancakeFinish", "loop": false},
	BLOCK_ENGAGE_DEFENDER: {"scene": BLOCK_ENGAGE_DEFENDER_SCENE, "source": &"BlockEngageDefender",
			"loop": true},
	SnapAirClips.CENTER_SNAP: {"scene": CENTER_SNAP_SCENE, "source": &"CenterSnap", "loop": false},
	SnapAirClips.JUMP_AIR: {"scene": JUMP_AIR_SCENE, "source": &"JumpAir", "loop": false, "ball_hand": true},
	SnapAirClips.SWAT_LEAP: {"scene": SWAT_LEAP_SCENE, "source": &"SwatLeap", "loop": false},
	SnapAirClips.LAND_RUN: {"scene": LAND_RUN_SCENE, "source": &"LandRun", "loop": false, "ball_hand": true},
	SnapAirClips.LAND_STAND: {"scene": LAND_STAND_SCENE, "source": &"LandStand", "loop": false,
			"ball_hand": true},
	CARRIER_DIVE: {"path": "res://assets/animations/carrier_dive.glb", "source": &"CarrierDive",
			"loop": false, "ball_hand": true},
	BIG_HIT_REACT_CLIP: {"path": "res://assets/animations/big_hit_react.glb", "source": &"BigHitReact",
			"loop": false},
	GRAB_STRUGGLE_CARRIER: {"path": "res://assets/animations/grab_struggle_carrier.glb",
			"source": &"GrabStruggleCarrier", "loop": true},
	GRAB_HOLD_DEFENDER: {"path": "res://assets/animations/grab_hold_defender.glb",
			"source": &"GrabHoldDefender", "loop": true},
	PRESS_JAM_DEFENDER: {"path": "res://assets/animations/press_jam_defender.glb",
			"source": &"PressJamDefender", "loop": false},
	PRESS_JAM_RECEIVER: {"path": "res://assets/animations/press_jam_receiver.glb",
			"source": &"PressJamReceiver", "loop": false},
	BREAK_FREE_CARRIER: {"path": "res://assets/animations/break_free_carrier.glb",
			"source": &"BreakFreeCarrier", "loop": false},
	BREAK_FREE_DEFENDER: {"path": "res://assets/animations/break_free_defender.glb",
			"source": &"BreakFreeDefender", "loop": false},
	HURDLED_FALL: {"path": "res://assets/animations/hurdled_fall.glb", "source": &"HurdledFall",
			"loop": false},
	GET_UP_PRONE: {"path": "res://assets/animations/get_up_prone.glb", "source": &"GetUpProne",
			"loop": false, "ball_hand": true},
	SHED_SWIM: {"path": "res://assets/animations/shed_swim.glb", "source": &"ShedSwim", "loop": false},
	SHED_SWIM_LEFT: {"path": "res://assets/animations/shed_swim.glb", "source": &"ShedSwim",
			"loop": false, "side_mirror": true},
	SHED_RIP: {"path": "res://assets/animations/shed_rip.glb", "source": &"ShedRip", "loop": false},
	SHED_RIP_LEFT: {"path": "res://assets/animations/shed_rip.glb", "source": &"ShedRip",
			"loop": false, "side_mirror": true},
	SHED_POWER: {"path": "res://assets/animations/shed_power.glb", "source": &"ShedPower", "loop": false},
	STYLE_RUN_THROUGH_LEGS: {"path": "res://assets/animations/style_run_through_legs.glb",
			"source": &"StyleRunThroughLegs", "loop": true, "ball_hand": true},
	STYLE_RUN_BACKWARDS: {"path": "res://assets/animations/style_run_backwards.glb",
			"source": &"StyleRunBackwards", "loop": true, "ball_hand": true},
	STYLE_RUN_DANCE: {"path": "res://assets/animations/style_run_dance.glb",
			"source": &"StyleRunDance", "loop": true, "ball_hand": true},
	QB_THROW_BEHIND_BACK: {"path": "res://assets/animations/qb_throw_behind_back.glb",
			"source": &"QBThrowBehindBack", "loop": false, "ball_hand": true},
	QB_THROW_THROUGH_LEGS: {"path": "res://assets/animations/qb_throw_through_legs.glb",
			"source": &"QBThrowThroughLegs", "loop": false, "ball_hand": true},
	FUMBLE_JARRED: {"path": "res://assets/animations/fumble_jarred.glb", "source": &"FumbleJarred",
			"loop": false, "ball_hand": true},
	CELEBRATE_SPIKE: {"path": "res://assets/animations/celebrate_spike.glb", "source": &"CelebrateSpike",
			"loop": false, "ball_hand": true},
	CELEBRATE_BACKFLIP: {"path": "res://assets/animations/celebrate_backflip.glb",
			"source": &"CelebrateBackflip", "loop": false, "ball_hand": true},
	CELEBRATE_ARCADE_POSE: {"path": "res://assets/animations/celebrate_arcade_pose.glb",
			"source": &"CelebrateArcadePose", "loop": false, "ball_hand": true},
	TAUNT_HIGH_STEP: {"path": "res://assets/animations/taunt_high_step.glb", "source": &"TauntHighStep",
			"loop": true, "ball_hand": true},
	WHISTLE_TIRED: {"path": "res://assets/animations/whistle_tired.glb", "source": &"WhistleTired",
			"loop": true, "ball_hand": true},
	GAME_WIN_CHEER: {"path": "res://assets/animations/game_win_cheer.glb", "source": &"GameWinCheer",
			"loop": true, "ball_hand": true},
	GAME_LOSS_DEJECTED: {"path": "res://assets/animations/game_loss_dejected.glb",
			"source": &"GameLossDejected", "loop": true, "ball_hand": true},
	CarrierRunClips.TURN_IN_PLACE_LEFT_90: {"path": "res://assets/animations/turn_in_place_left_90.glb",
			"source": &"TurnInPlaceLeft90", "loop": false, "ball_hand": true,
			"opposite": CarrierRunClips.TURN_IN_PLACE_RIGHT_90},
	CarrierRunClips.TURN_IN_PLACE_RIGHT_90: {"path": "res://assets/animations/turn_in_place_right_90.glb",
			"source": &"TurnInPlaceRight90", "loop": false, "ball_hand": true,
			"opposite": CarrierRunClips.TURN_IN_PLACE_LEFT_90},
	CarrierMoveClips.TRUCK_SHOULDER: {"path": "res://assets/animations/truck_shoulder.glb",
			"source": &"TruckShoulder", "loop": false, "ball_hand": true},
	CarrierMoveClips.JUKE_HOP_LEFT: {"path": "res://assets/animations/juke_hop_left.glb",
			"source": &"JukeHopLeft", "loop": false, "ball_hand": true,
			"opposite": CarrierMoveClips.JUKE_HOP_RIGHT},
	CarrierMoveClips.JUKE_HOP_RIGHT: {"path": "res://assets/animations/juke_hop_right.glb",
			"source": &"JukeHopRight", "loop": false, "ball_hand": true,
			"opposite": CarrierMoveClips.JUKE_HOP_LEFT},
	CarrierMoveClips.HEAD_FAKE_LEFT: {"path": "res://assets/animations/head_fake_left.glb",
			"source": &"HeadFakeLeft", "loop": false, "ball_hand": true,
			"opposite": CarrierMoveClips.HEAD_FAKE_RIGHT},
	CarrierMoveClips.HEAD_FAKE_RIGHT: {"path": "res://assets/animations/head_fake_right.glb",
			"source": &"HeadFakeRight", "loop": false, "ball_hand": true,
			"opposite": CarrierMoveClips.HEAD_FAKE_LEFT},
	CarrierMoveClips.TRUCKED_FALL: {"path": "res://assets/animations/trucked_fall.glb",
			"source": &"TruckedFall", "loop": false, "ball_hand": true},
	TacklingClips.TACKLE_LUNGE_WRAP: {"path": "res://assets/animations/tackle_lunge_wrap.glb",
			"source": &"TackleLungeWrap", "loop": false},
	TacklingClips.TACKLE_LUNGE_BIG_HIT: {"path": "res://assets/animations/tackle_lunge_big_hit.glb",
			"source": &"TackleLungeBigHit", "loop": false},
	TacklingClips.TACKLE_WHIFF_STUMBLE: {"path": "res://assets/animations/tackle_whiff_stumble.glb",
			"source": &"TackleWhiffStumble", "loop": false},
	TacklingClips.PUMP_FAKE_BITE: {"path": "res://assets/animations/pump_fake_bite.glb",
			"source": &"PumpFakeBite", "loop": false},
	BallPlayClips.RECOVER_SCOOP: {"path": "res://assets/animations/recover_scoop.glb",
			"source": &"RecoverScoop", "loop": false, "ball_hand": true},
	BallPlayClips.RECOVER_FALL_ON: {"path": "res://assets/animations/recover_fall_on.glb",
			"source": &"RecoverFallOn", "loop": false, "ball_hand": true},
	Style2Clips.STYLE_SPIN: {"path": "res://assets/animations/style_spin.glb",
			"source": &"StyleSpin", "loop": false, "ball_hand": true},
	Style2Clips.STYLE_DIVE: {"path": "res://assets/animations/style_dive.glb",
			"source": &"StyleDive", "loop": false, "ball_hand": true},
	Style2Clips.STYLE_TRUCK: {"path": "res://assets/animations/style_truck.glb",
			"source": &"StyleTruck", "loop": false, "ball_hand": true},
	Style2Clips.CELEBRATE_SHIMMY: {"path": "res://assets/animations/celebrate_shimmy.glb",
			"source": &"CelebrateShimmy", "loop": false},
	Style2Clips.CELEBRATE_BOW: {"path": "res://assets/animations/celebrate_bow.glb",
			"source": &"CelebrateBow", "loop": false},
	Style2Clips.CELEBRATE_DOUBLE_FLEX: {"path": "res://assets/animations/celebrate_double_flex.glb",
			"source": &"CelebrateDoubleFlex", "loop": false},
	Style2Clips.CELEBRATE_KNEE_SLIDE: {"path": "res://assets/animations/celebrate_knee_slide.glb",
			"source": &"CelebrateKneeSlide", "loop": false},
	Style2Clips.CELEBRATE_POINT_SKY: {"path": "res://assets/animations/celebrate_point_sky.glb",
			"source": &"CelebratePointSky", "loop": false},
	Style2Clips.CELEBRATE_SACK: {"path": "res://assets/animations/celebrate_sack.glb",
			"source": &"CelebrateSack", "loop": false},
	Style2Clips.CELEBRATE_PICK: {"path": "res://assets/animations/celebrate_pick.glb",
			"source": &"CelebratePick", "loop": false},
	Style2Clips.CELEBRATE_BIG_HIT: {"path": "res://assets/animations/celebrate_big_hit.glb",
			"source": &"CelebrateBigHit", "loop": false},
	Style2Clips.CELEBRATE_FORCED_FUMBLE: {"path": "res://assets/animations/celebrate_forced_fumble.glb",
			"source": &"CelebrateForcedFumble", "loop": false},
}
## Carrier locomotion clips (#752, batch 7) for the carrier_locomotion blend space.
const CARRIER_LOCO_CLIPS := {
	CarrierRunClips.CARRIER_IDLE: {"path": "res://assets/animations/carrier_idle.glb",
			"source": &"CarrierIdle", "loop": true, "ball_hand": true},
	CarrierRunClips.CARRIER_JOG: {"path": "res://assets/animations/carrier_jog.glb",
			"source": &"CarrierJog", "loop": true, "ball_hand": true},
	CarrierRunClips.CARRIER_SPRINT: {"path": "res://assets/animations/carrier_sprint.glb",
			"source": &"CarrierSprint", "loop": true, "ball_hand": true},
}
## Clips that are inputs of the tree's `tackle` transition after the two wrap clips,
## in this order (#634). Same entry keys as MOVE_CLIPS.
const TACKLE_CLIPS := {
	TACKLE_BIG_HIT_DEFENDER: {"scene": TACKLE_BIG_HIT_DEFENDER_SCENE, "source": &"TackleBigHitDefender",
			"loop": false},
	TACKLE_BIG_HIT_CARRIER: {"scene": TACKLE_BIG_HIT_CARRIER_SCENE, "source": &"TackleBigHitCarrier",
			"loop": false, "ball_hand": true},
	TacklingClips.TACKLE_WRAP_BEHIND_DEFENDER: {"path": "res://assets/animations/tackle_wrap_behind_defender.glb",
			"source": &"TackleWrapBehindDefender", "loop": false},
	TacklingClips.TACKLE_WRAP_BEHIND_CARRIER: {"path": "res://assets/animations/tackle_wrap_behind_carrier.glb",
			"source": &"TackleWrapBehindCarrier", "loop": false, "ball_hand": true},
	# Throw players (Haymaker): TackleMotion plays them, like the big hit.
	THROW_PLAYER_DEFENDER: {"path": "res://assets/animations/throw_player_defender.glb",
			"source": &"ThrowPlayerDefender", "loop": false},
	THROWN_PLAYER_CARRIER: {"path": "res://assets/animations/thrown_player_carrier.glb",
			"source": &"ThrownPlayerCarrier", "loop": false, "ball_hand": true},
}
## Batch-4 snap and air clips (#739). SnapAirClips decides which one shows.
const CENTER_STANCE := SnapAirClips.CENTER_STANCE
const CENTER_SNAP := SnapAirClips.CENTER_SNAP
const QB_SHOTGUN_STANCE := SnapAirClips.QB_SHOTGUN_STANCE
const QB_CATCH_SNAP := SnapAirClips.QB_CATCH_SNAP
const JUMP_AIR := SnapAirClips.JUMP_AIR
const SWAT_LEAP := SnapAirClips.SWAT_LEAP
const LAND_RUN := SnapAirClips.LAND_RUN
const LAND_STAND := SnapAirClips.LAND_STAND
const CENTER_STANCE_SCENE := preload("res://assets/animations/center_stance.glb")
const CENTER_SNAP_SCENE := preload("res://assets/animations/center_snap.glb")
const QB_SHOTGUN_STANCE_SCENE := preload("res://assets/animations/qb_shotgun_stance.glb")
const JUMP_AIR_SCENE := preload("res://assets/animations/jump_air.glb")
const SWAT_LEAP_SCENE := preload("res://assets/animations/swat_leap.glb")
const LAND_RUN_SCENE := preload("res://assets/animations/land_run.glb")
const LAND_STAND_SCENE := preload("res://assets/animations/land_stand.glb")
## Playback speed of the authored clips that are not fitted to a gameplay time (#517):
## the fall plays a little fast so a knocked-down blocker is down by the time the
## controller has him there.
const KNOCKDOWN_FALL_CLIP_SCALE := 1.5
## The run start plays when a body leaves a standstill (speed above this, in m/s) for a run.
const RUN_START_FROM_MPS := 0.3
## The run start plays at most this much faster than its authored 0.333 s, and never slower
## than 1x: it is fitted to the time the body takes to reach its run speed (#711), so a quick
## player's first step is not late.
const RUN_START_MAX_SCALE := 2.0
## The run stop plays at most this much faster than the stop it fits, and no slower than 0.8x.
const RUN_STOP_MAX_SCALE := 2.0
## Share of its play time a cut, run start or run stop clip keeps playing before the stick
## (a new plant, a release, a re-press) can drop or restart it, so mashing does not cut
## every clip to its first frames. Hits, wall moves, hurdles, dives and carrier moves still
## take over at once.
const MIN_CLIP_SHARE := 0.6
## Clips a new stick input may not cut short: the juke plays out in full after the move
## (its clip is longer than the move), the others for MIN_CLIP_SHARE.
const HELD_CLIPS := [JUKE_LEFT, JUKE_RIGHT, SPIN_MOVE, Style2Clips.STYLE_SPIN,
		PLANT_CUT_LEFT, PLANT_CUT_RIGHT, RUN_START, RUN_STOP,
		STANCE_START_THREE_POINT, STANCE_START_TWO_POINT,
		CarrierMoveClips.TRUCK_SHOULDER, Style2Clips.STYLE_TRUCK,
		CarrierMoveClips.JUKE_HOP_LEFT, CarrierMoveClips.JUKE_HOP_RIGHT,
		CarrierMoveClips.HEAD_FAKE_LEFT, CarrierMoveClips.HEAD_FAKE_RIGHT]
## What the center's snap holds against until the ball has left his hand (#739).
const SNAP_HOLDS_OFF := [&"", PLANT_CUT_LEFT, PLANT_CUT_RIGHT, RUN_START, RUN_STOP,
		BLOCK_ENGAGE_BLOCKER, BLOCK_ENGAGE_DEFENDER]
## What may cut a held clip short only after its hold: locomotion and the stick clips.
const SOFT_WANTS := [&"", PLANT_CUT_LEFT, PLANT_CUT_RIGHT, RUN_START, RUN_STOP,
		STANCE_START_THREE_POINT, STANCE_START_TWO_POINT]
## When the hurdle clip's feet come down (frame 11 of 30 fps), in seconds.
const HURDLE_TOUCHDOWN_S := 11.0 / 30.0
## The style hurdle clip's feet come down on frame 26 of 34; the last 8 frames are on the ground.
const STYLE_HURDLE_TOUCHDOWN_S := 26.0 / 30.0
const BLEND_PARAM := "parameters/locomotion/blend_position"
const CARRIER_SPACE_PARAM := "parameters/carrier_locomotion/blend_position"
const CARRIER_BLEND_PARAM := "parameters/locomotion_blend/blend_amount"
const SCALE_PARAM := "parameters/time_scale/scale"
const MOVE_TRANSITION_PARAM := "parameters/move/transition_request"
const MOVE_CURRENT_STATE_PARAM := "parameters/move/current_state"
const DROPBACK_SCALE_PARAM := "parameters/qb_dropback_scale/scale"
const MOVE_XFADE_S := 0.08
const JUKE_CLIP_SCALE := 1.3
const SPIN_CLIP_SCALE := 1.3
const TACKLE_TRANSITION_PARAM := "parameters/tackle/transition_request"
const STANCE_TRANSITION_PARAM := "parameters/stance/transition_request"

static var _wrap_clip_cache: Dictionary = {}
static var _stance_clip_cache: Dictionary = {}
static var _move_clip_cache: Dictionary = {}

@export var tuning: PlayerVisualTuning = DEFAULT_TUNING
## Footsteps, landings and wall touches as data (#550).
@export var anim_events: AnimEventTable = DEFAULT_ANIM_EVENTS
## Style runs, taunts and celebrations (issue #394).
@export var flair: FlairTuning = DEFAULT_FLAIR
## Fatigue (issue #354): the whistle_tired threshold the dead-ball clip reads (#758).
@export var fatigue: FatigueTuning = DEFAULT_FATIGUE
## Wall and fence reaction pose numbers (#551).
@export var wall_react: WallReactTuning = DEFAULT_WALL_REACT
## Pre-snap stances by role (#525).
@export var stance_tuning: StanceTuning = DEFAULT_STANCE
## The QB's dropback footwork and pocket stance (issue #439).
@export var drop: QBDropTuning = DEFAULT_DROP
## Left <-> right bone-swap table for runtime clip mirroring (#632).
@export var bone_mirror_table: BoneMirrorTable = DEFAULT_BONE_MIRROR_TABLE
## The body this follows. Left empty, the parent node is used.
@export var controller: PlayerController

var animation_player: AnimationPlayer
var animation_tree: AnimationTree
## Walks the step phase and picks the event rows it crosses (#550).
var event_clock := AnimEventClock.new()
## Shows the events' particle bursts at the feet (#550).
var turf_dust: TurfDust
var _was_airborne := false

## The values last sent to the tree, for tests and the demo readout.
var blend_position := 0.0
var time_scale := 1.0
## The run motion last applied, for tests and the demo readout: forward lean and
## roll into a turn in radians (positive lean is forward; roll is negative when
## the top goes to the body's left), bounce in meters and shoulder twist.
var lean_rad := 0.0
var bank_rad := 0.0
var bob_m := 0.0
var sway_rad := 0.0
## The style in use (set from the controller's player data each frame).
var run_style: RunStyleTuning

var _sprint_clip: StringName = SPRINT
var _tackle_clip: StringName = &""
var _move_clip: StringName = &""
var _move_clip_age_s := 0.0
## Seconds since this carrier stumbled through a tackle (#634); INF when not.
var _stumble_age_s := INF
## Seconds since this carrier had the ball jarred loose (#745); INF when not.
var _fumble_age_s := INF
## Seconds since this blocker pancaked his man (PR 717); INF when not.
var _pancake_age_s := INF
## The cut, run start or run stop clip being played (#630), its age, its speed and whether
## it just started again (a second plant restarts the clip).
var _timed_clip: StringName = &""
var _timed_clip_age_s := INF
var _timed_clip_scale := 1.0
var _timed_restart := false
var _was_planting := false
var _was_released := true
var _loco_prev_speed := 0.0
var _move_clips_ready: Dictionary = {}
var _move_clips_mirrored := false
var _owns_anim_library := false
var _suppress_carrier_procedural := false
## The snap, jump, swat and landing clips (#739), and whether the ball has just been snapped.
var snap_air := SnapAirClips.new()
var carrier_run := CarrierRunClips.new()
var carrier_move_clips := CarrierMoveClips.new()
var tackling_clips := TacklingClips.new()
## Batch 10 ball plays (#755): handoff, pump fake, catches, drop and fumble recovery.
@export var ball_play_tuning: BallPlayTuning = DEFAULT_BALL_PLAY
var ball_play := BallPlayClips.new()
## World direction from the handing-off QB to the back, for his chest to turn to.
var _handoff_dir := Vector3.ZERO
var _snap_pending := false
var _stride_phase := 0.0
var _amplitude := 0.0
var _last_speed := 0.0
var _last_yaw := 0.0
var _has_yaw := false
## Seconds since the last wall jump spring started; INF before the first.
var spring_age_s := INF

var _rest := Transform3D.IDENTITY
## Flair (issue #394): the pose, a blend into the style run, and the clocks of the
## taunt and celebration being drawn (-1 when none).
var _flair_pose := Transform3D.IDENTITY
var _style_run_blend := 0.0
var _taunt_age_s := -1.0
var _celebrate_age_s := -1.0
var _celebrate_kind := 0
## The FlairPose.Taunt kind the current taunt picked (set when taunted, #738):
## it chooses the taunt's clip, so a roster-index pick cannot drift mid-taunt.
var _taunt_kind := -1
## Dead-ball and match-end clips (issue #758): the match phase this body saw
## last, the final scores per team (indexed by team), and this body's fatigue
## energy (0..1, set by whoever runs FatigueTracker; 1.0 = fresh until then).
## _dead_ball_entry_s is the per-player offset this body enters a dead-ball
## loop at, so a team never moves in sync (DeadBallClips.start_offset_s).
var _match_phase := MatchStateMachine.Phase.NONE
var _team_scores: Array[int] = [0, 0]
var _fatigue_energy := 1.0
var _dead_ball_entry_s := 0.0
## The throw being drawn (#263): the windup's length and age while winding up, and
## seconds since the release; INF when not.
var _windup_s := 0.0
## Where the throw being drawn is going (#388): the flat yaw to the target in the
## body's own axes, and the trick throw if the Style modifier was held.
var _aim_yaw := 0.0
## The throw's flat world direction (#704): the chest twists toward it on the run.
var _aim_dir := Vector3.ZERO
## The legs clip a throw on the run keeps playing under the upper body (#704).
var _on_run_legs := &""
var _trick := Trick.NONE
var _windup_age_s := INF
var _release_age_s := INF
var _watched_ball: Ball
var _held_ball: Ball
var _ball_grip := BallGrip.new()
var _watched_tackle: Tackle
## The throw pose last computed, composed in _write_transform().
var _throw_pose := Transform3D.IDENTITY
## The wall run or spring pose last computed (identity when neither), composed
## with the run motion in _write_transform().
var _wall_pose := Transform3D.IDENTITY
## The rest transform before the body's build width is applied (set_build()).
var _rest_unbuilt := Transform3D.IDENTITY
## Width scale from the player's weight (#793): linemen stand wider than skill players.
var build_width := 1.0
## Whole-body scale from the player's height (#888, PlayerLook.scale_for). The run
## clips play slower by the same share, so a bigger stride covers the same ground.
var body_scale := 1.0
## Wall or fence reaction (#551): seconds since it started (INF when none), what kind,
## how strong, and the wall's normal in world space.
var _react_age_s := INF
var _react_kind := WallReactPose.Kind.WALL
var _react_scale := 0.0
var _react_normal := Vector3.ZERO
var _since_react_s := INF
var _react_pose := Transform3D.IDENTITY
## The authored bounce clip drawing the reaction, or &"" when the coded pose is the fallback.
var _react_clip: StringName = &""
var _react_restart := false
## Current one-shot action (#288) and seconds elapsed since it started.
var _action: Action = Action.NONE
var _action_age_s := INF
## The action's pose comes from a clip (the strip swipe's upper-body layer, #737): the
## coded pose is off while it plays.
var _action_clip_drawn := false
## Smooth 0..1 blend for a carrier dive (CarrierMoves.State.DIVE).
var _dive_blend := 0.0
## Turf slide after a dive (#389): seconds since the dive ended, INF when none.
var _slide_age_s := INF
var _was_diving := false
## The wall just kicked off, in world space (#392), so the kick-off pose can tip
## and shift the body away from it while the body turns.
var _spring_wall_normal := Vector3.ZERO
## Action pose last computed, composed in _write_transform().
var _action_pose := Transform3D.IDENTITY
## Poses the ball carrier moves (#391); null without a controller or clips.
var carrier_motion: CarrierMotion
## Bone-level QB throwing motion (#418); null without a controller or clips.
var throw_motion: ThrowMotion
## Bone-level tackle wrap, dive, big-hit, struggle & ground-hold motion (#421).
var tackle_motion: TackleMotion
## QB dropback footwork (#439); null without a controller or clips.
var dropback_motion: DropbackMotion
## Pocket stance (#439): 0 to 1 eased in once the QB is set, the yaw it gives the
## body (toward the throwing-arm sideline), and the yaw a throw's windup starts from.
var _stance_blend := 0.0
var _stance_yaw := 0.0
var _stance_pose := Transform3D.IDENTITY
## The authored clip drawing the throw under way (#704): QB_THROW_BULLET, QB_THROW_LOB
## or a trick throw (#745) through the `move` transition, QB_THROW_ON_RUN on the upper
## body, or &"" when the throw is drawn in code (a trick throw on the run, a left-hander
## on the run, a model without the clips).
var _throw_clip: StringName = &""
## Seconds into the option pitch clip, INF when none is playing.
var _pitch_age_s := INF
## Upper-body layer (#549): an authored clip on the spine and arms only, over the run
## clips. Catch hands play when a pass is about to arrive; play_upper_body() plays any
## clip in UpperBodyLayer.CLIPS (docs/upper-body-layer.md).
@export var upper_body_tuning: UpperBodyTuning = DEFAULT_UPPER_BODY
var upper_body := UpperBodyLayer.new()
var _upper_body_ready := false
## The upper-layer clips in the library are the mirrored copies (a left-handed player, #737).
var _upper_clips_mirrored := false
## A catch is already under way for the pass in the air, so it plays once per throw.
var _catch_hands_played := false
var _last_carrier_move_state := CarrierMoves.State.NONE
var _last_juke_side := 0
## Catch reach IK (#553): the hands reach for an incoming pass. Switch it off with
## `enabled = false` in data/players/catch_reach_tuning.tres or set_catch_reach_enabled().
@export var catch_reach_tuning: CatchReachTuning = DEFAULT_CATCH_REACH
var catch_reach: CatchReach
## Torso twist (#714): turns the upper body toward a target while the legs run their
## own way. Callers drive it (torso_twist.look_toward / set_target_yaw, set_weight,
## release); it does nothing until one sets a weight. Switch it off with
## `enabled = false` in data/players/torso_twist_tuning.tres.
@export var torso_twist_tuning: TorsoTwistTuning = DEFAULT_TORSO_TWIST
var torso_twist: TorsoTwist
## The foot lock (#704): pins a planted foot to the turf while the body above it
## brakes or drifts, so the throw plant's feet do not slide. Tune it, or switch it
## off, in data/players/foot_lock_tuning.tres.
@export var foot_lock_tuning: FootLockTuning = DEFAULT_FOOT_LOCK
var foot_lock: FootLock
var _pocket_twist_on := false
## Pre-snap stances (#525): the role the stance is picked from, whether the play is
## in its pre-snap phase, the crouch's pose code, and the stance clip's state.
var stance_role: StringName = &""
var stance_motion: StanceMotion
var _pre_snap := false
## Stance kind -> true once its clip is in the library.
var _stance_clips_ready: Dictionary = {}
var _stance_clip_on := false
## The stance kind whose clip was last on, and seconds since it went off (#730).
var _stance_left_kind: StringName = &""
var _stance_left_age_s := INF
## Seconds since the snap while the stance clip is still held for a late start.
var _stance_linger_s := 0.0
## Seconds since the QB's drop ended in the pocket (#730), and whether it was running.
var _drop_set_age_s := INF
var _was_dropping := false
var _move_node: AnimationNodeTransition
var _stance_node: AnimationNodeTransition
## The crouch's drop, composed in _write_transform().
var _stance_drop_pose := Transform3D.IDENTITY
var _throw_start_yaw := 0.0

## Line play (#393): lockup, shed and knockdown poses, composed in _write_transform().
var _line_pose := Transform3D.IDENTITY
## Eased 0 to 1 while a block holds this body, and which side of it he is on.
var _lockup_blend := 0.0
## The blocker's hand pin eases on its own, so a block ending does not snap the arms.
var _hands_weight := 0.0
var _hands_defender: PlayerController = null
var _hands_skeleton: Skeleton3D = null
var _lockup_is_blocker := false
## The shed move this defender is playing (Blocking.ShedMove) or -1, its age and side.
var _shed_move := -1
var _shed_age_s := 0.0
var _shed_side := 1.0
## Seconds on the ground after a Power move (-1 when not down) and since he got up (-1).
var _down_age_s := -1.0
var _getup_age_s := -1.0
## The knockdown falls forward (a hurdled tackler, #514) rather than backward.
var _knockdown_forward := false
## The hurdled tackler was in a dive tackle when the hurdle beat him (#737): his fall
## starts from the dive's pose.
var _hurdled_diver := false
## The knocked-back defender's reaction clip (#737): which, its age, the clip second it
## starts at (a bounce starts at the landing) and whether it just started again.
var _bhr_clip: StringName = &""
var _bhr_age_s := INF
var _bhr_from_s := 0.0
var _bhr_restart := false
## The break-free clip playing once after a grab escape (Haymaker), and its age.
var _grab_fx_clip: StringName = &""
var _grab_fx_age_s := INF
## The press jam role this body showed last frame, and seconds since it began (INF: none).
var _press_role: StringName = &""
var _press_age_s := INF
## The pitch clip on the upper body (qb_pitch_lateral or a grabbed pitch) and the
## clip time it started from.
var _pitch_clip: StringName = &""
var _pitch_start_s := PITCH_CLIP_START_S
## Seconds since the carrier's dive landed (-1 when he has not dived): he lies prone,
## then gets up with get_up_prone (#737).
var _dive_down_age_s := -1.0
var _dive_was_style := false
var _watched_blocking: Blocking = null
var _watched_events: EventsBus = null
## Shadow/afterimage trail behind running user-controlled players in Yeet Mode (#450).
var yeet_trail: YeetTrail = null
## Yeet mode look (#813): ribbons, ghost heat, sparks, embers, glow pool, rim heat.
@export var yeet_fx: YeetFxTuning = DEFAULT_YEET_FX
## Foot-plant crouch & lean pose during PlayerMovement.is_planting().
var _plant_blend := 0.0
var _plant_sign := 0.0
var _plant_pose := Transform3D.IDENTITY


func _ready() -> void:
	for e in tuning.validate():
		push_error("PlayerVisual: invalid tuning: %s" % e)
	if controller == null:
		controller = get_parent() as PlayerController
	_refresh_style()
	_rest_unbuilt = transform
	_rest = _rest_unbuilt * _build_transform()
	if controller != null:
		controller.wall_jumped.connect(_on_wall_jumped)
		controller.wall_impact.connect(_on_wall_impact)
		controller.taunted.connect(_on_taunted)
		controller.celebrated.connect(_on_celebrated)
		controller.wall_run_started.connect(_on_wall_touch)
		controller.wall_catch_started.connect(_on_wall_touch)
		controller.jumped.connect(snap_air.jumped)
		controller.hurdled.connect(snap_air.hurdled)
		controller.swatted.connect(snap_air.swatted)
		controller.wall_jumped.connect(snap_air.off_wall)
		controller.wall_run_ended.connect(snap_air.off_wall)
		controller.dive_landed.connect(_on_dive_landed)
	# Dead-ball clips (issue #758): the phase decides the whistle and match-end
	# loops, match_scored keeps the final scores for the win/loss pick.
	_watch_events()
	for e in anim_events.validate():
		push_error("PlayerVisual: invalid anim event table: %s" % e)
	event_clock.set_table(anim_events)
	turf_dust = TurfDust.new()
	turf_dust.name = "TurfDust"
	add_child(turf_dust)
	yeet_trail = YeetTrail.new()
	yeet_trail.name = "YeetTrail"
	add_child(yeet_trail)
	var trail_bus: EventsBus = controller.events if is_instance_valid(controller) and is_instance_valid(controller.events) else null
	yeet_trail.bind_events(trail_bus)
	for e in flair.validate():
		push_error("PlayerVisual: invalid flair tuning: %s" % e)
	if yeet_fx != null:
		for e in yeet_fx.validate():
			push_error("PlayerVisual: invalid Yeet fx tuning: %s" % e)
	for e in wall_react.validate():
		push_error("PlayerVisual: invalid wall react tuning: %s" % e)
	animation_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation_player == null:
		push_error("PlayerVisual: model has no AnimationPlayer")
		return
	_ensure_tackle_wrap_clips()
	_ensure_stance_clips()
	_ensure_move_clips()
	_ensure_upper_body_clips()
	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	add_child(animation_tree)
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = _build_tree()
	animation_tree.active = true
	_init_tree_params()
	for e in upper_body_tuning.validate():
		push_error("PlayerVisual: invalid upper-body tuning: %s" % e)
	for e in catch_reach_tuning.validate():
		push_error("PlayerVisual: invalid catch reach tuning: %s" % e)
	catch_reach = CatchReach.new(catch_reach_tuning)
	for e in ball_play_tuning.validate():
		push_error("PlayerVisual: invalid ball play tuning: %s" % e)
	for e in torso_twist_tuning.validate():
		push_error("PlayerVisual: invalid torso twist tuning: %s" % e)
	torso_twist = TorsoTwist.new(torso_twist_tuning)
	for e in foot_lock_tuning.validate():
		push_error("PlayerVisual: invalid foot lock tuning: %s" % e)
	foot_lock = FootLock.new(foot_lock_tuning)
	for e in stance_tuning.validate():
		push_error("PlayerVisual: invalid stance tuning: %s" % e)
	if controller != null:
		carrier_motion = CarrierMotion.new(controller)
		throw_motion = ThrowMotion.new()
		tackle_motion = TackleMotion.new(controller)
		dropback_motion = DropbackMotion.new()
		stance_motion = StanceMotion.new()
		var skeleton := find_child("Skeleton3D", true, false) as Skeleton3D
		animation_tree.mixer_applied.connect(func() -> void:
			if tackle_motion.active_clip() != &"":
				foot_lock.reset()
				_pose_ball_grip(skeleton)  # a downed carrier still has the ball in hand
				return
			# The twist goes first: the poses after it that aim a limb at a point
			# (the catch reach) then aim from the twisted chest.
			torso_twist.pose_bones(skeleton)
			if not _is_carrier_procedural_suppressed():
				carrier_motion.pose_bones(skeleton)
			throw_motion.pose_bones(skeleton)
			tackle_motion.pose_bones(skeleton)
			if _move_clip != QB_DROPBACK:
				dropback_motion.pose_bones(skeleton)
			if not _has_stance_clip(stance_motion.kind()):
				stance_motion.pose_bones(skeleton, stance_tuning)
			catch_reach.pose_bones(skeleton)
			_pose_block_hands(skeleton)
			_pose_ball_grip(skeleton)
			# Last, on the finished pose: the legs no other code pose touches after it.
			foot_lock.pose_bones(skeleton, skeleton.get_global_transform_interpolated(),
					wants_foot_lock(), controller.get_speed(), animation_tree.get_process_delta_time()))
	apply(0.0, false, false)


func _watch_events() -> void:
	var target: EventsBus = controller.events if is_instance_valid(controller) and is_instance_valid(controller.events) else null
	if target == _watched_events and (target == null or is_instance_valid(_watched_events)):
		return
	if is_instance_valid(_watched_events):
		if _watched_events.match_phase_changed.is_connected(_on_dead_ball_phase_changed):
			_watched_events.match_phase_changed.disconnect(_on_dead_ball_phase_changed)
		if _watched_events.match_scored.is_connected(_on_dead_ball_scored):
			_watched_events.match_scored.disconnect(_on_dead_ball_scored)
	_watched_events = target
	if is_instance_valid(_watched_events):
		_watched_events.match_phase_changed.connect(_on_dead_ball_phase_changed)
		_watched_events.match_scored.connect(_on_dead_ball_scored)


func _exit_tree() -> void:
	if is_instance_valid(controller):
		if controller.wall_jumped.is_connected(_on_wall_jumped):
			controller.wall_jumped.disconnect(_on_wall_jumped)
		if controller.wall_impact.is_connected(_on_wall_impact):
			controller.wall_impact.disconnect(_on_wall_impact)
		if controller.taunted.is_connected(_on_taunted):
			controller.taunted.disconnect(_on_taunted)
		if controller.celebrated.is_connected(_on_celebrated):
			controller.celebrated.disconnect(_on_celebrated)
		if controller.wall_run_started.is_connected(_on_wall_touch):
			controller.wall_run_started.disconnect(_on_wall_touch)
		if controller.wall_catch_started.is_connected(_on_wall_touch):
			controller.wall_catch_started.disconnect(_on_wall_touch)
		if controller.jumped.is_connected(snap_air.jumped):
			controller.jumped.disconnect(snap_air.jumped)
			controller.hurdled.disconnect(snap_air.hurdled)
			controller.swatted.disconnect(snap_air.swatted)
			controller.wall_jumped.disconnect(snap_air.off_wall)
			controller.wall_run_ended.disconnect(snap_air.off_wall)
		if controller.dive_landed.is_connected(_on_dive_landed):
			controller.dive_landed.disconnect(_on_dive_landed)
	if is_instance_valid(_watched_events):
		if _watched_events.match_phase_changed.is_connected(_on_dead_ball_phase_changed):
			_watched_events.match_phase_changed.disconnect(_on_dead_ball_phase_changed)
		if _watched_events.match_scored.is_connected(_on_dead_ball_scored):
			_watched_events.match_scored.disconnect(_on_dead_ball_scored)
	_watched_events = null
	if is_instance_valid(_watched_ball):
		_watched_ball.throw_started.disconnect(_on_throw_started)
		_watched_ball.throw_aimed.disconnect(_on_throw_aimed)
		_watched_ball.throw_released.disconnect(_on_throw_released)
		_watched_ball.throw_cancelled.disconnect(_on_throw_cancelled)
		_watched_ball.lateraled.disconnect(_on_lateraled)
	_watched_ball = null
	if is_instance_valid(_watched_tackle):
		_watched_tackle.tackle_attempted.disconnect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.disconnect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
		_watched_tackle.tackler_tossed.disconnect(_on_tackler_tossed)
		_watched_tackle.broken_tackle_contact.disconnect(_on_broken_tackle_contact)
		if _watched_tackle.tackler_mowed_down.is_connected(_on_tackler_mowed_down):
			_watched_tackle.tackler_mowed_down.disconnect(_on_tackler_mowed_down)
		_watched_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		_watched_tackle.grab_ended.disconnect(_on_grab_ended)
	_watched_tackle = null
	if is_instance_valid(_watched_blocking):
		_watched_blocking.shed_move.disconnect(_on_shed_move)
		_watched_blocking.defender_pancaked.disconnect(_on_defender_pancaked)
	_watched_blocking = null
	if tackle_motion != null:
		tackle_motion.disconnect_signals()
	if yeet_trail != null and is_instance_valid(yeet_trail):
		yeet_trail.clear()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(controller):
		return
	spring_age_s += delta
	_watch_ball()
	_watch_tackle()
	_watch_blocking()
	_watch_events()
	_step_line(delta)
	_step_hands(delta)
	_step_throw(delta)
	_step_dropback(delta)
	_step_pre_snap(delta)
	_step_upper_body(delta)
	_step_catch_reach(delta)
	_step_torso_twist(delta)
	_apply_wall_pose()
	var diving := controller.carrier_moves.state == CarrierMoves.State.DIVE
	_step_action(delta, diving)
	_step_flair(delta)
	_step_wall_react(delta)
	if carrier_motion != null:
		carrier_motion.step(delta)
	if tackle_motion != null:
		tackle_motion.step(delta)
	_sync_tackle_clip()
	_move_clip_age_s += delta
	_stumble_age_s += delta
	_fumble_age_s += delta
	_pancake_age_s += delta
	if _bhr_age_s < INF:
		_bhr_age_s += delta
	if _grab_fx_age_s < INF:
		_grab_fx_age_s += delta
	_step_press(delta)
	if _dive_down_age_s >= 0.0:
		_dive_down_age_s += delta
		if _dive_down_age_s >= _dive_down_total_s():
			_dive_down_age_s = -1.0
			_dive_was_style = false
	_step_locomotion_clips(delta)
	_step_snap_air(delta)
	if tackle_motion != null:
		tackle_motion.big_hit_clips = _has_move_clip(TACKLE_BIG_HIT_DEFENDER) \
				and _has_move_clip(TACKLE_BIG_HIT_CARRIER)
		tackle_motion.wrap_behind_clips = _has_move_clip(TacklingClips.TACKLE_WRAP_BEHIND_DEFENDER) \
				and _has_move_clip(TacklingClips.TACKLE_WRAP_BEHIND_CARRIER)
		tackle_motion.throw_clips = _has_move_clip(THROW_PLAYER_DEFENDER) \
				and _has_move_clip(THROWN_PLAYER_CARRIER)
		tackle_motion.dive_land_clip = _has_move_clip(TACKLE_WHIFF_LAND)
	var tackle_active := tackle_motion != null and tackle_motion.is_active()
	var tackle_down := tackle_motion != null and tackle_motion.is_grounded_or_falling()
	var down := diving or tackle_down
	var airborne := controller.is_airborne() or controller.is_wall_catching()
	_refresh_style()
	_step_plant(delta)
	var planting := _plant_blend > 0.05
	# While the drop's footwork is posed in code the locomotion clip holds still (#439),
	# and so does a pocket backpedal after the drop (#654).
	var backpedaling := is_dropping_back() or is_pocket_backpedaling()
	var yaw_rate := _yaw_rate(delta)
	carrier_run.step_carrier_blend(delta, held_ball() != null, _has_carrier_loco_clips())
	if animation_tree != null:
		animation_tree.set(CARRIER_BLEND_PARAM, carrier_run.carrier_blend)
	var carrier_active := controller.carrier_moves != null and controller.carrier_moves.state != CarrierMoves.State.NONE
	carrier_run.step_turn(delta, controller.get_speed(), yaw_rate, not airborne,
			down or carrier_active or is_in_action() or is_in_line_play() or is_in_flair() or tackle_active or backpedaling,
			RUN_START_FROM_MPS, _clip_length(CarrierRunClips.TURN_IN_PLACE_LEFT_90),
			_clip_length(CarrierRunClips.TURN_IN_PLACE_RIGHT_90))
	carrier_move_clips.step(delta)
	tackling_clips.step(delta)
	var lost_ball := held_ball() != null and held_ball().state != Ball.State.HELD
	ball_play.step(delta, controller.get_speed(), tackle_active or diving or lost_ball, ball_play_tuning)
	_sync_move_clip()
	apply(0.0 if backpedaling else controller.get_speed(), airborne, down, delta)
	if planting and not airborne and not down and animation_tree != null:
		time_scale = minf(time_scale, 0.25)
		animation_tree.set(SCALE_PARAM, time_scale)
	_step_anim_events(delta, airborne, down)
	# The wall run, action poses and authored move clips have their own lean, so run motion eases out.
	step_motion(delta, controller.get_speed(), yaw_rate,
			airborne or controller.is_wall_running(),
			down or is_in_action() or is_in_line_play() or is_in_flair() or tackle_active or _move_clip != &"" \
			or backpedaling)
	if yeet_trail != null and is_instance_valid(yeet_trail):
		var bus_now: EventsBus = controller.events if is_instance_valid(controller.events) else null
		yeet_trail.bind_events(bus_now)
		yeet_trail.step(delta, controller, tuning, yeet_fx)


## Fires the data events (#550): the gait rows the step phase crossed this frame, and
## the landing row on the frame a runner touches down. Public so tests can drive it.
func _step_anim_events(delta: float, airborne: bool, down: bool) -> void:
	if airborne:
		_was_airborne = true
		return
	if _was_airborne:
		_was_airborne = false
		_fire_trigger(AnimEventTable.LAND)
	var speed := controller.get_speed() if controller != null else 0.0
	var clip := event_clock.clip_for_speed(speed)
	var length_clip := CarrierRunClips.gait_length_clip(clip, carrier_run.is_carrier_active())
	var length_s := 0.0
	if length_clip != &"" and animation_player != null and animation_player.has_animation(length_clip):
		length_s = animation_player.get_animation(length_clip).length
	elif clip != &"" and animation_player != null and animation_player.has_animation(clip):
		length_s = animation_player.get_animation(clip).length
	elif clip != &"":
		length_s = 2.0 / maxf(tuning.stride_hz, 0.01)
	for e in event_clock.step(delta, length_s, time_scale, speed, true, down):
		_fire_event(e, speed)


func _on_wall_touch(_wall_normal: Vector3 = Vector3.ZERO) -> void:
	_fire_trigger(AnimEventTable.WALL_TOUCH)


func _fire_trigger(trigger: StringName) -> void:
	var speed := controller.get_speed() if controller != null else 0.0
	for e in anim_events.events_for(trigger):
		if speed >= e.min_speed_mps:
			_fire_event(e, speed)


func _fire_event(e: AnimEvent, speed_mps: float) -> void:
	var pos := controller.global_position if controller != null else global_position
	if e.particle_id != &"" and turf_dust != null:
		turf_dust.burst(anim_events.find_particle(e.particle_id), pos)
	anim_event.emit(e, pos, speed_mps)


## Active Yeet Mode afterimage ghost count, for tests (#450).
func yeet_trail_ghost_count() -> int:
	return yeet_trail.ghost_count() if yeet_trail != null and is_instance_valid(yeet_trail) else 0


## Follows the controller's ball for its throw signals (the ball is handed to the
## body after this node is ready, so look each frame).
func _watch_ball() -> void:
	var ball := controller.ball
	if ball == _watched_ball:
		return
	if is_instance_valid(_watched_ball):
		_watched_ball.throw_started.disconnect(_on_throw_started)
		_watched_ball.throw_aimed.disconnect(_on_throw_aimed)
		_watched_ball.throw_released.disconnect(_on_throw_released)
		_watched_ball.throw_cancelled.disconnect(_on_throw_cancelled)
		_watched_ball.lateraled.disconnect(_on_lateraled)
	_watched_ball = ball if is_instance_valid(ball) else null
	if _watched_ball != null:
		_watched_ball.throw_started.connect(_on_throw_started)
		_watched_ball.throw_aimed.connect(_on_throw_aimed)
		_watched_ball.throw_released.connect(_on_throw_released)
		_watched_ball.throw_cancelled.connect(_on_throw_cancelled)
		_watched_ball.lateraled.connect(_on_lateraled)


## Follows the controller's tackle node for tackle, strip and hit-react cues (#288).
func _watch_tackle() -> void:
	var tackle := controller.tackle
	if tackle == _watched_tackle:
		return
	if is_instance_valid(_watched_tackle):
		_watched_tackle.tackle_attempted.disconnect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.disconnect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
		_watched_tackle.tackler_tossed.disconnect(_on_tackler_tossed)
		_watched_tackle.broken_tackle_contact.disconnect(_on_broken_tackle_contact)
		if _watched_tackle.tackler_mowed_down.is_connected(_on_tackler_mowed_down):
			_watched_tackle.tackler_mowed_down.disconnect(_on_tackler_mowed_down)
		_watched_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		_watched_tackle.grab_ended.disconnect(_on_grab_ended)
	_watched_tackle = tackle if is_instance_valid(tackle) else null
	if _watched_tackle != null:
		_watched_tackle.tackle_attempted.connect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.connect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.connect(_on_tackle_resolved)
		_watched_tackle.tackler_tossed.connect(_on_tackler_tossed)
		_watched_tackle.broken_tackle_contact.connect(_on_broken_tackle_contact)
		_watched_tackle.tackler_mowed_down.connect(_on_tackler_mowed_down)
		_watched_tackle.move_beat_tackle.connect(_on_move_beat_tackle)
		_watched_tackle.grab_ended.connect(_on_grab_ended)


func _on_tackle_attempted(_carrier: Node3D, tackler: Node3D, attempt: int) -> void:
	if not _is_me(tackler):
		return
	match attempt:
		Tackle.Attempt.BIG_HIT:
			play_action(Action.BIG_HIT)
		Tackle.Attempt.DIVE:
			play_action(Action.DIVE_TACKLE)
		_:
			play_action(Action.TACKLE)


func _on_strip_attempted(_carrier: Node3D, tackler: Node3D) -> void:
	if _is_me(tackler):
		play_action(Action.STRIP)
		# The swipe clip draws the arm itself; the coded lean is the fallback (#737).
		_action_clip_drawn = play_upper_body(STRIP_SWIPE)


func _on_tackle_resolved(carrier: Node3D, _tackler: Node3D, outcome: int) -> void:
	if not _is_me(carrier):
		return
	if outcome == Tackle.Outcome.BIG_HIT:
		play_action(Action.BIG_HIT_REACT)
	elif outcome == Tackle.Outcome.STUMBLE and _has_move_clip(BROKEN_TACKLE_STUMBLE):
		# The clip is the stumble; the coded recoil would double it (#634).
		_stumble_age_s = 0.0
	elif outcome == Tackle.Outcome.FUMBLE and _has_move_clip(FUMBLE_JARRED):
		# The ball knocked loose: the clip is the jolt, the coded recoil would double it (#745).
		_fumble_age_s = 0.0
	elif outcome in [Tackle.Outcome.STUMBLE, Tackle.Outcome.WRAP, Tackle.Outcome.FUMBLE]:
		play_action(Action.HIT_REACT)


## A style stiff arm threw this defender aside (#391).
func _on_tackler_tossed(_carrier: Node3D, tackler: Node3D) -> void:
	if not _is_me(tackler):
		return
	if not _start_bhr_clip(BIG_HIT_REACT_CLIP, 0.0):
		play_action(Action.BIG_HIT_REACT)


## A defender beaten by a truck falls flat and gets up through the knockdown path (#753).
func _on_move_beat_tackle(_carrier: Node3D, tackler: Node3D, move: int) -> void:
	if not _is_me(tackler) or move != CarrierMoves.State.TRUCK:
		return
	if not _has_move_clip(CarrierMoveClips.TRUCKED_FALL):
		return
	_bhr_age_s = INF
	carrier_move_clips.start_trucked_fall(
			_clip_length(CarrierMoveClips.TRUCKED_FALL), tuning.knockdown_getup_s)


## A broken tackle mowed the tackler down (tackle feel): the carrier throws a stiff
## arm, the tackler takes the trucked fall (or the big-hit bounce without the clip).
func _on_tackler_mowed_down(carrier: Node3D, tackler: Node3D) -> void:
	if _is_me(carrier):
		if not upper_body.is_playing() or upper_body.active_clip() in HIT_REACT_YIELDS_TO:
			play_upper_body(&"stiff_arm")
	elif _is_me(tackler) and _has_move_clip(CarrierMoveClips.TRUCKED_FALL):
		_bhr_age_s = INF
		carrier_move_clips.start_trucked_fall(
				_clip_length(CarrierMoveClips.TRUCKED_FALL), tuning.knockdown_getup_s)


## A broken tackle with contact (#737). The carrier who ran through it jolts with the
## upper-body hit_react clip, his legs still running; the defender who was knocked back
## bounces, landing from the toss's airtime on, since a bounce has no air part.
func _on_broken_tackle_contact(carrier: Node3D, tackler: Node3D, _armor: bool) -> void:
	# A grab escape plays the break-free pair instead (Haymaker).
	if _grab_fx_age_s == 0.0 and (_is_me(carrier) or _is_me(tackler)):
		return
	if _is_me(carrier):
		# Never cut a throw, a pitch or a catch the arms are already doing.
		if not upper_body.is_playing() or upper_body.active_clip() in HIT_REACT_YIELDS_TO:
			play_upper_body(HIT_REACT_CLIP)
	elif _is_me(tackler):
		if carrier_move_clips.is_trucked_down():
			return
		# A defender in a wall move is not knocked back (Tackle._knock_back_defender), and a
		# diver's lunge already ends in its own landing: neither bounces.
		if controller.wall_moves != null and controller.wall_moves.state != WallMoves.State.NONE:
			return
		if _move_clip == TACKLE_DIVE_AIR or _move_clip == TACKLE_WHIFF_LAND:
			return
		_start_bhr_clip(BIG_HIT_REACT_CLIP, big_hit_react_landing_s())


## A grab is over (Haymaker): a carrier who broke free bursts out with the break-free
## pair. A grab that ends in a tackle or a throw plays those clips instead.
func _on_grab_ended(carrier: Node3D, tackler: Node3D, escaped: bool) -> void:
	if not escaped:
		return
	var clip := &""
	if _is_me(carrier):
		clip = BREAK_FREE_CARRIER
	elif _is_me(tackler):
		clip = BREAK_FREE_DEFENDER
	if clip == &"" or not _has_move_clip(clip):
		return
	_grab_fx_clip = clip
	_grab_fx_age_s = 0.0


## Tracks how long this body has been in a press jam (PressJam sets press_jam_role).
func _step_press(delta: float) -> void:
	var role := controller.press_jam_role if controller != null else &""
	if role != _press_role:
		_press_role = role
		_press_age_s = 0.0 if role != &"" else INF
	elif _press_age_s < INF:
		_press_age_s += delta


## The press clip this body should show: once, from the jam's start, while it lasts.
func _press_clip() -> StringName:
	if _press_role == &"":
		return &""
	var clip := PRESS_JAM_DEFENDER if _press_role == &"defender" else PRESS_JAM_RECEIVER
	if not _has_move_clip(clip) or _press_age_s >= _clip_play_s(clip):
		return &""
	return clip


## The grab clip this body should show (Haymaker), or &"" with none.
func _grab_clip() -> StringName:
	if _grab_fx_clip != &"" and _grab_fx_age_s < _clip_play_s(_grab_fx_clip):
		return _grab_fx_clip
	var tackle := controller.tackle if controller != null else null
	if not is_instance_valid(tackle):
		return &""
	if tackle.is_grabbed(controller) and _has_move_clip(GRAB_STRUGGLE_CARRIER):
		return GRAB_STRUGGLE_CARRIER
	if (tackle.is_grabbing(controller) or tackle.is_piling(controller)) and _has_move_clip(GRAB_HOLD_DEFENDER):
		return GRAB_HOLD_DEFENDER
	return &""


## Seconds the toss keeps a defender in the air: up and down at the pop speed (#391). Where
## the big_hit_react clip's landing frame is.
func big_hit_react_landing_s() -> float:
	if controller == null or controller.carrier_moves == null or controller.carrier_moves.tuning == null \
			or controller.tuning == null or controller.tuning.gravity_mps2 <= 0.0:
		return 0.0
	return 2.0 * controller.carrier_moves.tuning.style_stiff_arm_toss_pop_mps / controller.tuning.gravity_mps2


## Starts the big_hit_react clip `from_s` seconds in. False when the model lacks it.
func _start_bhr_clip(clip: StringName, from_s: float) -> bool:
	if not _has_move_clip(clip):
		return false
	_bhr_clip = clip
	_bhr_from_s = clampf(from_s, 0.0, maxf(animation_player.get_animation(clip).length - 0.05, 0.0))
	_bhr_age_s = 0.0
	_bhr_restart = true
	return true


## Seconds the reaction clip stays on screen from where it starts.
func _bhr_play_s() -> float:
	if _bhr_clip == &"" or not _has_move_clip(_bhr_clip):
		return 0.0
	return (animation_player.get_animation(_bhr_clip).length - _bhr_from_s) \
			/ maxf(_clip_scale(_bhr_clip), 0.01)


func _on_dive_landed() -> void:
	_dive_down_age_s = 0.0


## Triggers a one-shot action motion (#288). Public so tests can drive it.
func play_action(action: Action) -> void:
	_action = action
	_action_clip_drawn = false
	_action_age_s = 0.0 if action != Action.NONE else INF


## The action currently driving the pose (DIVE takes priority while diving).
func current_action() -> Action:
	if _dive_blend > 0.01 or _slide_age_s < tuning.dive_slide_s:
		return Action.DIVE
	return _action


func is_in_action() -> bool:
	return current_action() != Action.NONE


func _step_action(delta: float, diving: bool) -> void:
	_dive_blend = _ease(_dive_blend, 1.0 if diving else 0.0, delta)
	if not diving and _dive_blend < 0.005:
		_dive_blend = 0.0
	# The turf slide (#389) starts the moment the dive ends and holds the layout.
	if diving:
		_slide_age_s = INF
	elif _was_diving:
		_slide_age_s = 0.0
	elif _slide_age_s < INF:
		_slide_age_s += delta
	_was_diving = diving
	if _action != Action.NONE:
		_action_age_s += delta
		if _action_age_s >= _action_duration(_action):
			_action = Action.NONE
			_action_age_s = INF
	var left := controller != null and controller.player_data != null \
			and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	var layout := maxf(_dive_blend, slide_blend(_slide_age_s, tuning))
	if layout > 0.0:
		# The carrier_dive / style_dive clip carries the lunge and the slide itself (#737, #757).
		var style_dive_on := controller != null and controller.carrier_moves != null \
				and (controller.carrier_moves.is_style_move or _dive_was_style)
		var has_dive_clip := Style2Clips.dive_clip_for(style_dive_on,
				_has_move_clip(Style2Clips.STYLE_DIVE), _has_move_clip(CARRIER_DIVE)) != &""
		_action_pose = Transform3D.IDENTITY if has_dive_clip else dive_pose(layout, tuning)
	else:
		match _action:
			Action.TACKLE:
				_action_pose = tackle_pose(_action_age_s, Tackle.Attempt.WRAP, tuning)
			Action.BIG_HIT:
				_action_pose = tackle_pose(_action_age_s, Tackle.Attempt.BIG_HIT, tuning)
			Action.DIVE_TACKLE:
				# The dive clips carry their own lean and height (#634).
				_action_pose = Transform3D.IDENTITY if _dive_tackle_clip() != &"" \
						or (_down_age_s >= 0.0 and _knockdown_forward and _has_move_clip(HURDLED_FALL)) \
						else tackle_pose(_action_age_s, Tackle.Attempt.DIVE, tuning)
			Action.STRIP:
				_action_pose = Transform3D.IDENTITY if _action_clip_drawn \
						else strip_pose(_action_age_s, left, tuning)
			Action.HIT_REACT:
				_action_pose = hit_react_pose(_action_age_s, false, tuning)
			Action.BIG_HIT_REACT:
				_action_pose = hit_react_pose(_action_age_s, true, tuning)
			_:
				_action_pose = Transform3D.IDENTITY


func _action_duration(action: Action) -> float:
	match action:
		Action.TACKLE, Action.BIG_HIT, Action.DIVE_TACKLE:
			return tuning.tackle_lunge_s
		Action.STRIP:
			return tuning.strip_swipe_s
		Action.HIT_REACT, Action.BIG_HIT_REACT:
			return tuning.hit_react_s
	return 0.0


## Envelope that snaps to 1.0 in the first quarter of `duration_s` and settles
## smoothly back to 0.0 over the remaining three quarters.
static func _action_envelope(age_s: float, duration_s: float) -> float:
	if age_s < 0.0 or duration_s <= 0.0 or age_s >= duration_s:
		return 0.0
	var t := age_s / duration_s
	if t < 0.25:
		var u := t / 0.25
		return u * u * (3.0 - 2.0 * u)
	var u := 1.0 - (t - 0.25) / 0.75
	return u * u * (3.0 - 2.0 * u)


## Horizontal dive layout (#288): pitches forward close to the turf as blend goes
## from 0 to 1, and settles upright as blend returns to 0.
static func dive_pose(blend: float, t: PlayerVisualTuning) -> Transform3D:
	var k := clampf(blend, 0.0, 1.0)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var basis := Basis.from_euler(Vector3(deg_to_rad(t.dive_pitch_deg) * k, 0.0, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	var shift := Vector3(0.0, -t.dive_drop_m * k, t.dive_reach_m * k)
	return Transform3D(basis, pivot - basis * pivot + shift)


## How much of the dive layout is still held while the body skids to a stop after
## a dive (#389): 1 at the landing, easing to 0 over dive_slide_s.
static func slide_blend(age_s: float, t: PlayerVisualTuning) -> float:
	if t.dive_slide_s <= 0.0 or age_s < 0.0 or age_s >= t.dive_slide_s:
		return 0.0
	var u := 1.0 - age_s / t.dive_slide_s
	return u * u * (3.0 - 2.0 * u)


## Tackle, big-hit or dive-tackle lunge (#288).
static func tackle_pose(age_s: float, attempt: int, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.tackle_lunge_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var pitch_deg := t.tackle_pitch_deg
	var lunge_m := t.tackle_lunge_m
	var drop_m := 0.12
	var twist_deg := 0.0
	if attempt == Tackle.Attempt.BIG_HIT:
		pitch_deg = t.big_hit_pitch_deg
		lunge_m = t.big_hit_lunge_m
		drop_m = 0.18
		twist_deg = 16.0
	elif attempt == Tackle.Attempt.DIVE:
		pitch_deg = t.dive_pitch_deg
		lunge_m = t.big_hit_lunge_m
		drop_m = t.dive_drop_m
	var basis := Basis.from_euler(Vector3(deg_to_rad(pitch_deg) * k, deg_to_rad(twist_deg) * k, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, -drop_m * k, lunge_m * k))


## Strip-ball swipe (#288): forward lean + torso twist into the dominant-hand swipe.
static func strip_pose(age_s: float, left_handed: bool, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.strip_swipe_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var twist := deg_to_rad(t.strip_twist_deg) * k
	if left_handed:
		twist = -twist
	var basis := Basis.from_euler(Vector3(deg_to_rad(t.strip_pitch_deg) * k, twist, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, 0.0, t.strip_reach_m * k))


## Brief backward recoil when the carrier takes a hit or stumble (#288).
static func hit_react_pose(age_s: float, heavy: bool, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.hit_react_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var pitch := -deg_to_rad(t.big_hit_react_pitch_deg if heavy else t.hit_react_pitch_deg) * k
	var back_m := (-0.25 if heavy else -0.15) * k
	var basis := Basis.from_euler(Vector3(pitch, 0.0, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, 0.0, back_m))


## True while a taunt or celebration holds the body (the run motion eases out).
func is_in_flair() -> bool:
	return _taunt_age_s >= 0.0 or _celebrate_age_s >= 0.0


## The variant this body plays from an order list (by roster index, repeatable).
func _pick(order: Array[int]) -> int:
	if order.is_empty():
		return 0
	var index := controller.roster_index if controller != null and controller.roster_index >= 0 else 0
	return order[index % order.size()]


func _step_flair(delta: float) -> void:
	var running := controller.is_style_running() and _celebrate_age_s < 0.0
	_style_run_blend = move_toward(_style_run_blend, 1.0 if running else 0.0,
			delta / maxf(flair.style_run_blend_s, 0.001))
	var pivot := tuning.pivot_height_m
	# The authored style run carries its own fold, half-turn or sway, and its own blend in
	# and out (the move transition's cross-fade); the coded pose is the fallback (#745).
	var pose := Transform3D.IDENTITY if style_run_clip() != &"" \
			else FlairPose.style_run_pose(_pick(flair.style_run_order), _stride_phase,
			_style_run_blend, flair, pivot)
	if _taunt_age_s >= 0.0:
		_taunt_age_s += delta
		var length := maxf(controller.carrier_tuning.taunt_duration_s, 0.001)
		# A taunt that another move, a tackle or the end of the play cancelled stops here.
		if _taunt_age_s >= length or not controller.carrier_moves.is_taunting():
			_taunt_age_s = -1.0
			# Its upper-layer clip stops with it (#738). A hit react or a throw that
			# took the layer over mid-taunt keeps playing.
			if upper_body.active_clip() in TAUNT_UPPER_CLIPS:
				stop_upper_body()
		else:
			var kind := _taunt_kind if _taunt_kind >= 0 else _pick(flair.taunt_order)
			# While the taunt's authored clip plays (#738) the coded taunt pose is
			# off; without the clip (or when play_upper_body could not start it) the
			# coded pose stays as the fallback.
			if not _taunt_clip_is_on(kind):
				pose = FlairPose.taunt_pose(kind, _taunt_age_s / length, flair, pivot) * pose
	if _celebrate_age_s >= 0.0:
		_celebrate_age_s += delta
		if _celebrate_age_s >= flair.celebration_s:
			_celebrate_age_s = -1.0
		else:
			# The celebration's clip drives the body while the model has it (#738);
			# the coded celebration pose stays as the fallback without it.
			var clip := _celebration_clip(_celebrate_kind)
			if clip == &"" or not _has_move_clip(clip):
				pose = FlairPose.celebration_pose(_celebrate_kind, _celebrate_age_s / flair.celebration_s,
						flair, pivot) * pose
	_flair_pose = pose


## The authored clip of the style run this body is on (#745), looked up by his pick from
## flair.style_run_order, or &"" when he is not on one or the model lacks the clip (the
## coded FlairPose.style_run_pose stays then).
func style_run_clip() -> StringName:
	if flair == null or flair.style_run_order.is_empty():
		return &""
	var kind := _pick(flair.style_run_order)
	if kind < 0 or kind >= STYLE_RUN_CLIPS.size():
		return &""
	var clip := STYLE_RUN_CLIPS[kind]
	return clip if _has_move_clip(clip) else &""


## True while the style run's clip is wanted on screen: Turbo and Style held on the run and
## no celebration drawn over it.
func _style_run_clip_wanted() -> StringName:
	if controller == null or not controller.is_style_running() or _celebrate_age_s >= 0.0:
		return &""
	return style_run_clip()


## Playback speed of a style run loop (#745): its two steps keep pace with the run clips'
## stride, `stride_hz` steps a second at the run clips' own time scale.
static func style_run_clip_scale(length_s: float, run_time_scale: float, stride_hz: float) -> float:
	if length_s <= 0.0 or stride_hz <= 0.0:
		return 1.0
	return maxf(length_s * stride_hz * run_time_scale * 0.5, 0.0)


func _on_taunted() -> void:
	_taunt_age_s = 0.0
	_taunt_kind = _pick(flair.taunt_order)
	# The chest thump and the ball spin play their upper-layer clips for the taunt's
	# length (#738); false (no clip in the model) keeps the coded taunt pose.
	match _taunt_kind:
		FlairPose.Taunt.CHEST_THUMP:
			play_upper_body(TAUNT_CHEST_THUMP_CLIP, controller.carrier_tuning.taunt_duration_s)
		FlairPose.Taunt.BALL_SPIN:
			play_upper_body(TAUNT_BALL_SPIN_CLIP, controller.carrier_tuning.taunt_duration_s)


func _on_celebrated(kind: int) -> void:
	_celebrate_kind = kind if kind >= 0 else _pick(flair.celebration_order)
	# Decision 2 (#738): a body without the ball never spikes; he takes the next
	# celebration in the order that is not the spike. The spike stays only when the
	# order has nothing else, spiking an imagined ball as before.
	if _celebrate_kind == FlairPose.Celebration.SPIKE and not _is_ball_holder():
		var order := flair.celebration_order
		var start := maxi(order.find(_pick(order)), 0)
		for i in order.size():
			var candidate: int = order[(start + 1 + i) % order.size()]
			if candidate != FlairPose.Celebration.SPIKE:
				_celebrate_kind = candidate
				break
	_celebrate_age_s = 0.0
	_taunt_age_s = -1.0
	# A celebration ends a taunt, so its upper-layer clip stops with it (#738).
	if upper_body.active_clip() in TAUNT_UPPER_CLIPS:
		stop_upper_body()


## The match phase for the dead-ball clips (#758). Entering a WHISTLE hold or
## GAME_END also picks this body's loop start offset, so a team at the whistle
## never moves in sync (DeadBallClips.start_offset_s: deterministic, never a
## random pick, so tests and replays can rely on it).
func _on_dead_ball_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_match_phase = phase
	if phase == MatchStateMachine.Phase.WHISTLE or phase == MatchStateMachine.Phase.GAME_END:
		var clip := DeadBallClips.dead_ball_clip(phase, DeadBallClips.is_tired(_fatigue_energy, fatigue),
				_my_score(), _other_score())
		var length_s := animation_player.get_animation(clip).length \
				if clip != &"" and animation_player != null and animation_player.has_animation(clip) else 0.0
		_dead_ball_entry_s = DeadBallClips.start_offset_s(_roster_entry_index(), length_s)


## Keeps the final scores per team for the GAME_END win/loss pick (#758).
func _on_dead_ball_scored(_team: int, _kind: int, _points: int, score_0: int, score_1: int) -> void:
	_team_scores = [score_0, score_1]


## This body's fatigue energy (0..1), set by whoever runs the FatigueTracker
## (issue #354). Fresh (1.0) until someone sets it, so the tired whistle clip
## stays off until the tracker is wired to the match.
func set_fatigue_energy(energy: float) -> void:
	_fatigue_energy = clampf(energy, 0.0, 1.0)


func _my_score() -> int:
	var team := _team_index()
	return _team_scores[team] if team >= 0 and team < _team_scores.size() else 0


func _other_score() -> int:
	var team := _team_index()
	return _team_scores[1 - team] if team == 0 or team == 1 else 0


## This body's team (its BallCatcher's team, like MatchYeetMeter.team_of), or
## -1 when it has none yet.
func _team_index() -> int:
	var catcher := controller.get_catcher() if controller != null else null
	return catcher.team if catcher != null and catcher.team >= 0 else -1


func _roster_entry_index() -> int:
	return controller.roster_index if controller != null and controller.roster_index >= 0 else 0


## True while this body's controller holds the ball (the match's scorer), so
## Decision 2 (#738) keeps the spike clip to him.
func _is_ball_holder() -> bool:
	return controller != null and controller.is_carrier()


## Whether the taunt's authored clip is on screen now: the high step on the whole
## body, the chest thump and the ball spin on the upper layer (#738). The coded
## taunt pose plays only while this is false.
func _taunt_clip_is_on(kind: int) -> bool:
	match kind:
		FlairPose.Taunt.HIGH_STEP:
			return _move_clip == TAUNT_HIGH_STEP
		FlairPose.Taunt.CHEST_THUMP:
			return upper_body.active_clip() == TAUNT_CHEST_THUMP_CLIP
		FlairPose.Taunt.BALL_SPIN:
			return upper_body.active_clip() == TAUNT_BALL_SPIN_CLIP
	return false


## The celebration's full-body clip for a FlairPose.Celebration kind, or &"" for
## a kind without a clip (#738, #757).
static func _celebration_clip(kind: int) -> StringName:
	return Style2Clips.celebration_clip_for(kind)


## Blocking is reached through the Tackle node, like the debug visualizer does.
func _watch_blocking() -> void:
	var blocking: Blocking = controller.tackle.blocking if controller.tackle != null else null
	if blocking == _watched_blocking:
		return
	if is_instance_valid(_watched_blocking):
		_watched_blocking.shed_move.disconnect(_on_shed_move)
		_watched_blocking.defender_pancaked.disconnect(_on_defender_pancaked)
	_watched_blocking = blocking if is_instance_valid(blocking) else null
	if _watched_blocking != null:
		_watched_blocking.shed_move.connect(_on_shed_move)
		_watched_blocking.defender_pancaked.connect(_on_defender_pancaked)


## Eases the hand pin toward the defender he holds. Kept apart from the posing so the
## arms keep easing off the last man after the block ends.
func _step_hands(delta: float) -> void:
	var held: PlayerController = null
	if _move_clip == BLOCK_ENGAGE_BLOCKER and _watched_blocking != null:
		held = _watched_blocking.defender_of(controller)
	var want := 0.0
	if held != null:
		if held != _hands_defender:
			_hands_defender = held
			_hands_skeleton = held.find_child("Skeleton3D", true, false) as Skeleton3D
		want = _lockup_blend * BlockHands.reach_weight(controller.global_position, controller.rotation.y,
				held.global_position, tuning.lockup_hand_front_dot, tuning.lockup_hand_max_gap_m)
	_hands_weight = move_toward(_hands_weight, want, delta / maxf(tuning.lockup_hand_ease_s, 0.001))


## The blocker's hands on the chest of the defender he holds (#730), over the lockup clip.
func _pose_block_hands(skeleton: Skeleton3D) -> void:
	if _hands_weight <= 0.0 or not is_instance_valid(_hands_defender):
		return
	var chest := _hands_defender.global_position + Vector3.UP * tuning.lockup_hand_fallback_height_m
	var bone := _hands_skeleton.find_bone("UpperChest") if is_instance_valid(_hands_skeleton) else -1
	if bone >= 0:
		chest = _hands_skeleton.get_global_transform_interpolated() * _hands_skeleton.get_bone_global_pose(bone).origin
	var world := skeleton.get_global_transform_interpolated()
	BlockHands.pose_bones(skeleton, world, BlockHands.wrist_targets(chest, world.origin,
			tuning.lockup_hand_depth_m, tuning.lockup_hand_spread_m), _hands_weight, tuning.lockup_hand_stretch)


## A blocker won his block outright (PR 717): he plays the finish; the defender's
## fall comes from Blocking.is_downed in _step_line.
func _on_defender_pancaked(blocker: PlayerController, _defender: PlayerController) -> void:
	if _is_me(blocker):
		_pancake_age_s = 0.0


## A defender beat his block (#393): he plays the move; a Power move also drops the blocker.
func _on_shed_move(blocker: PlayerController, defender: PlayerController, move: int, _knockdown: bool) -> void:
	if _is_me(defender):
		# Which side the defender goes past the blocker (+ toward his own left, the
		# body's +X), so Swim and Rip go past it whichever way he faces.
		var to_defender := defender.global_position - blocker.global_position
		play_shed_move(move, signf(defender.global_basis.x.dot(to_defender)))


## Starts a shed move (Blocking.ShedMove) on this body. Public so tests can drive it.
func play_shed_move(move: int, side := 1.0) -> void:
	_shed_move = move
	_shed_age_s = 0.0
	_shed_side = 1.0 if side >= 0.0 else -1.0


## True while a lockup, shed move or knockdown pose is showing.
func is_in_line_play() -> bool:
	return _lockup_blend > 0.01 or _shed_move >= 0 or _down_age_s >= 0.0 or _getup_age_s >= 0.0


## Eases the lockup in and out from what Blocking says now (so a play ending
## releases it), runs the shed move, and keeps a Power knockdown down until he is up.
func _step_line(delta: float) -> void:
	var blocking := _watched_blocking
	var is_blocker := blocking != null and blocking.is_blocking(controller)
	var is_held := blocking != null and blocking.is_held(controller)
	if is_blocker or is_held:
		_lockup_is_blocker = is_blocker
	var rate := delta / maxf(tuning.lockup_ease_s, 0.001)
	_lockup_blend = move_toward(_lockup_blend, 1.0 if (is_blocker or is_held) else 0.0, rate)
	var hurdled := _watched_tackle != null and _watched_tackle.is_hurdled(controller)
	var downed := hurdled or (blocking != null and blocking.is_downed(controller))
	if downed:
		if hurdled and _down_age_s < 0.0:
			_hurdled_diver = controller.lunge_attempt() == Tackle.Attempt.DIVE
		_knockdown_forward = hurdled
		_down_age_s = 0.0 if _down_age_s < 0.0 else _down_age_s + delta
		_getup_age_s = -1.0
	elif _down_age_s >= 0.0:
		# Back on his feet: ease up from the ground.
		_down_age_s = -1.0
		_getup_age_s = 0.0
	elif _getup_age_s >= 0.0:
		_getup_age_s += delta
		if _getup_age_s >= _line_getup_s():
			_getup_age_s = -1.0
	if _shed_move >= 0:
		_shed_age_s += delta
		if _shed_age_s >= shed_duration(_shed_move, tuning):
			_shed_move = -1
	var shed_clip := _shed_clip()
	# The authored lockup and shed clips carry the lean and the punch themselves (a shed
	# clip starts on the lockup's lean, so the coded lean would double it).
	var pose := Transform3D.IDENTITY if _lockup_clip() != &"" or shed_clip != &"" \
			else lockup_pose(_lockup_blend, _lockup_is_blocker, tuning)
	if _shed_move >= 0:
		if shed_clip == &"":
			pose = pose * shed_pose(_shed_move, _shed_age_s, _shed_side, tuning)
		else:
			# The clip steps past the blocker in place; the body still moves aside by the
			# coded shift so he goes round the blocker, not through him.
			pose = pose * Transform3D(Basis.IDENTITY,
					Vector3(shed_pose(_shed_move, _shed_age_s, _shed_side, tuning).origin.x, 0.0, 0.0))
	# The authored fall and get-up carry the body down and up themselves (#517).
	if (_down_age_s >= 0.0 or _getup_age_s >= 0.0) and _line_clip() == &"":
		pose = pose * knockdown_pose(_down_age_s, _getup_age_s, tuning, _knockdown_forward)
	_line_pose = pose


## Seconds the get-up after a knockdown lasts: a hurdled tackler's is the rules'
## hurdle_getup_s, so the coded window and the fitted get_up_prone clip end together.
func _line_getup_s() -> float:
	if _knockdown_forward:
		var hurdle_getup_s := _tackle_tuning_value(&"hurdle_getup_s")
		if hurdle_getup_s > 0.0:
			return hurdle_getup_s
	return tuning.knockdown_getup_s


## Seconds a shed move lasts.
static func shed_duration(move: int, t: PlayerVisualTuning) -> float:
	match move:
		Blocking.ShedMove.SWIM:
			return t.swim_s
		Blocking.ShedMove.RIP:
			return t.rip_s
		Blocking.ShedMove.POWER:
			return t.power_s
	return 0.0


## A body that pitches forward and shifts about the hips: the shared shape of the
## line poses. Forward is +Z; positive pitch leans forward.
static func _line_transform(t: PlayerVisualTuning, pitch_deg: float, yaw_deg: float, roll_deg: float,
		offset: Vector3) -> Transform3D:
	var basis := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), deg_to_rad(roll_deg)))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + offset)


## Lockup (#393): the blocker pitches forward and punches; the defender drives at pad
## level, lower. blend is 0 (free) to 1 (locked up).
static func lockup_pose(blend: float, is_blocker: bool, t: PlayerVisualTuning) -> Transform3D:
	if blend <= 0.0:
		return Transform3D.IDENTITY
	if is_blocker:
		return _line_transform(t, t.lockup_blocker_pitch_deg * blend, 0.0, 0.0,
				Vector3(0.0, 0.0, t.lockup_punch_m * blend))
	return _line_transform(t, t.lockup_defender_pitch_deg * blend, 0.0, 0.0,
			Vector3(0.0, -t.lockup_defender_drop_m * blend, 0.0))


## A shed move (#393) at age_s: Swim twists over the blocker's shoulder, Rip dips low and
## lunges past, Power lunges straight through. side is +1 or -1 (which way he goes).
static func shed_pose(move: int, age_s: float, side: float, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, shed_duration(move, t))
	if k <= 0.0:
		return Transform3D.IDENTITY
	match move:
		Blocking.ShedMove.SWIM:
			return _line_transform(t, 0.0, t.swim_yaw_deg * side * k, t.swim_roll_deg * side * k,
					Vector3(t.swim_shift_m * side * k, 0.0, 0.1 * k))
		Blocking.ShedMove.RIP:
			return _line_transform(t, t.rip_pitch_deg * k, -8.0 * side * k, 0.0,
					Vector3(t.rip_shift_m * side * k, -t.rip_drop_m * k, 0.1 * k))
		Blocking.ShedMove.POWER:
			return _line_transform(t, t.power_pitch_deg * k, 0.0, 0.0,
					Vector3(0.0, 0.0, t.power_lunge_m * k))
	return Transform3D.IDENTITY


## A blocker knocked down by a Power move (#393): falls backward over knockdown_fall_s and
## stays down while down_age_s is 0 or more; once getup_age_s is 0 or more he eases
## back up over knockdown_getup_s. Pass -1 for an age that is not running.
## A blocker falls backward; a hurdled diver (#514) goes down forward on his chest.
static func knockdown_pose(down_age_s: float, getup_age_s: float, t: PlayerVisualTuning,
		forward := false) -> Transform3D:
	var blend := 0.0
	if getup_age_s >= 0.0:
		blend = 1.0 - smoothstep(0.0, t.knockdown_getup_s, getup_age_s)
	elif down_age_s >= 0.0:
		blend = smoothstep(0.0, t.knockdown_fall_s, down_age_s)
	if blend <= 0.0:
		return Transform3D.IDENTITY
	var dir := 1.0 if forward else -1.0
	return _line_transform(t, dir * t.knockdown_pitch_deg * blend, 0.0, 0.0,
			Vector3(0.0, -t.knockdown_drop_m * blend, dir * t.knockdown_back_m * blend))



func _is_me(thrower: Node3D) -> bool:
	return thrower != null and (thrower == controller or thrower.get_parent() == controller)


func _on_throw_started(thrower: Node3D, windup_s: float) -> void:
	if _is_me(thrower):
		# The windup turns on from the stance's yaw, so the shoulder does not snap (#439).
		_throw_start_yaw = _stance_yaw
		_stance_blend = 0.0
		_stance_yaw = 0.0
		_windup_s = windup_s
		_windup_age_s = 0.0
		_release_age_s = INF
		_aim_yaw = 0.0
		_trick = Trick.NONE
		_end_throw_clip()


## The throw's target and Style modifier (#388): turn toward it and pick the trick.
func _on_throw_aimed(thrower: Node3D, aim: Vector3, style: bool) -> void:
	if not _is_me(thrower) or controller == null:
		return
	var local := controller.global_basis.inverse() * aim
	local.y = 0.0
	if local.length_squared() > 0.0001:
		_aim_yaw = atan2(local.x, local.z)
	_aim_dir = Vector3(aim.x, 0.0, aim.z)
	var left := controller.player_data != null and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	_trick = trick_for(local, left) if style else Trick.NONE
	_start_throw_clip()


## Picks and starts the authored clip for the throw just aimed (#704): on the run
## the upper-body clip over the legs, from a stop the bullet or the lob, or the trick
## clip of a Style throw (#745). A trick throw on the run or a model without the clips keeps the throw drawn in code.
func _start_throw_clip() -> void:
	var lob := _watched_ball != null and _watched_ball.windup_is_lob()
	var clip := throw_clip_for(_trick, controller.get_speed(), controller.pocket_set, lob,
			is_left_handed_carrier(), drop)
	_on_run_legs = &""
	if clip == QB_THROW_ON_RUN:
		if not play_upper_body(QB_THROW_ON_RUN, _throw_clip_play_s(QB_THROW_ON_RUN)):
			return
		# With the throw plant on (#704) his legs plant and step into the throw.
		if controller.is_throw_planting() and _has_move_clip(QB_THROW_PLANT):
			_on_run_legs = QB_THROW_PLANT
		# Otherwise his legs keep the pocket run they were in; only the chest turns.
		elif controller.is_pocket_locked() and controller.is_pocket_scrambling():
			_on_run_legs = QB_SCRAMBLE_RUN if controller.is_turbo_active() else QB_POCKET_MOVE
	elif clip != &"" and not _has_move_clip(clip):
		return
	_throw_clip = clip


## The clip a throw plays (#704), or &"" to draw it in code: at throw_on_run_min_mps and
## up, not set in the pocket, it is the throw on the run (the layer clip is mirrored at
## load for a left-hander, #760); otherwise the lob or the bullet (mirrored for a
## left-hander like the other ball-hand clips). A Style trick throw (#745) plays its own
## full-body clip from a stop; on the run it stays in code, since the clip plants its feet.
static func throw_clip_for(trick: Trick, speed_mps: float, pocket_set: bool, lob: bool,
		left_handed: bool, d: QBDropTuning) -> StringName:
	if d == null:
		return &""
	var on_run := speed_mps >= d.throw_on_run_min_mps and not pocket_set
	if trick != Trick.NONE:
		if on_run:
			return &""
		return QB_THROW_BEHIND_BACK if trick == Trick.BEHIND_BACK else QB_THROW_THROUGH_LEGS
	if on_run:
		return QB_THROW_ON_RUN
	return QB_THROW_LOB if lob else QB_THROW_BULLET


## Where a throw clip should be (seconds into it) for the throw's progress (#704):
## through the windup it reaches its release frame just as the ball leaves the hand,
## the last THROW_CLIP_WHIP_S at its own speed and the lift before it slowed to fill a
## longer windup (or all of it sped up for a shorter one); after the release it plays
## on at its own speed.
static func throw_clip_time(windup_age_s: float, windup_s: float, since_release_s: float,
		release_s: float) -> float:
	if since_release_s < INF:
		return release_s + since_release_s
	if windup_s <= 0.0:
		return release_s
	var age := clampf(windup_age_s, 0.0, windup_s)
	var whip := minf(THROW_CLIP_WHIP_S, release_s)
	if windup_s <= release_s or windup_s <= whip:
		return age * release_s / windup_s
	var lift_s := windup_s - whip
	if age <= lift_s:
		return age * (release_s - whip) / lift_s
	return release_s - whip + (age - lift_s)


## Seconds a throw clip is on screen for this throw: the windup, then the clip from
## its release frame to its end.
func _throw_clip_play_s(clip: StringName) -> float:
	if animation_player == null or not animation_player.has_animation(clip):
		return 0.0
	var length := animation_player.get_animation(clip).length
	return maxf(_windup_s, 0.0) + maxf(length - float(THROW_CLIP_RELEASE_S.get(clip, 0.0)), 0.0)


## True while the throw clip still has frames to show.
func _throw_clip_running() -> bool:
	if _throw_clip == &"" or animation_player == null or not animation_player.has_animation(_throw_clip):
		return false
	if is_winding_up():
		return true
	var after_s := animation_player.get_animation(_throw_clip).length \
			- float(THROW_CLIP_RELEASE_S.get(_throw_clip, 0.0))
	return _release_age_s < after_s


func _end_throw_clip() -> void:
	if _throw_clip == QB_THROW_ON_RUN and upper_body.active_clip() == QB_THROW_ON_RUN:
		stop_upper_body()
	_throw_clip = &""


## The throw clip (#704) or the lateral pitch clip being drawn on the body, or &"".
func active_throw_clip() -> StringName:
	return _throw_clip


## Plays the option pitch on the upper body when this body laterals (#704). The
## ball is already gone, so the clip starts just before its release frame.
func _on_lateraled(from: Node3D, to: Node3D) -> void:
	if not _is_me(from) or animation_player == null:
		return
	var clip := QB_PITCH_LATERAL
	var start_s := PITCH_CLIP_START_S
	# Held in a grab (Haymaker): the underhand flick, to the side the catcher is on.
	var tackle := controller.tackle if controller != null else null
	if is_instance_valid(tackle) and tackle.is_grabbed(controller):
		clip = grabbed_pitch_clip(controller.global_basis, controller.global_position,
				to.global_position if is_instance_valid(to) else controller.global_position)
		start_s = PITCH_GRABBED_START_S
	if not animation_player.has_animation(clip):
		return
	var length := animation_player.get_animation(clip).length
	if play_upper_body(clip, length - start_s):
		_pitch_clip = clip
		_pitch_start_s = start_s
		_pitch_age_s = 0.0


## The grabbed pitch toward `target`: the right-hand flick when it is on the body's
## right (local -x, facing +z), else the left one.
static func grabbed_pitch_clip(basis: Basis, from: Vector3, target: Vector3) -> StringName:
	var local := basis.inverse() * (target - from)
	return PITCH_LATERAL_GRABBED if local.x <= 0.0 else PITCH_LATERAL_GRABBED_LEFT


## Puts the body in (or out of) its pre-snap stance (#525): `role` picks the stance
## from the stance tuning (a formation role such as &"C", &"QB" or &"WR2"); with no
## role the last one is kept. Off on the snap, when the stance eases out.
func set_pre_snap(on: bool, role: StringName = &"") -> void:
	if role != &"":
		stance_role = role
	if on:
		snap_air.reset()
		carrier_run.reset()
		carrier_move_clips.reset()
		tackling_clips.reset()
		ball_play.reset()
		_snap_pending = false
	elif _pre_snap:
		_snap_pending = true
	_pre_snap = on
	if on:
		_dive_down_age_s = -1.0
		_dive_was_style = false


## The stance kind in effect right now, one of StanceTuning.KINDS or &"".
func stance_kind() -> StringName:
	return stance_motion.kind() if stance_motion != null else &""


## Is the three-point clip playing?
func is_stance_clip_on() -> bool:
	return _stance_clip_on


## Holds the stance while the play is pre-snap, the body is set (not shifting or in
## motion, not in the air) and its role has a stance. A stance with a clip crossfades
## it in; without the clip the two-point and under-center stances are posed in code,
## and the three-point one stays standing.
func _step_pre_snap(delta: float) -> void:
	if stance_motion == null or stance_tuning == null:
		return
	if _snap_pending:
		_snap_pending = false
		_on_snap()
	var kind := stance_tuning.stance_for(stance_role) if _pre_snap else &""
	# A center without his own clip takes the three-point stance (#739).
	if kind == StanceTuning.CENTER and not _has_stance_clip(kind):
		kind = StanceTuning.THREE_POINT
	# The shotgun stance has no coded pose either: without its clip the QB stands.
	if kind == StanceTuning.QB_GUN and not _has_stance_clip(kind):
		kind = &""
	# The three-point stance has no coded pose: without its clip the body stands.
	var usable := kind != &"" and (kind != StanceTuning.THREE_POINT or _has_stance_clip(kind))
	var holding := _pre_snap and usable and not controller.is_airborne() \
			and controller.get_speed() <= stance_tuning.break_speed_mps
	stance_motion.step(delta, kind, holding, stance_tuning)
	var clip_kind: StringName = kind if holding and _has_stance_clip(kind) else &""
	if _pre_snap:
		_stance_linger_s = 0.0
		_hands_weight = 0.0
	elif _stance_clip_on and (_stance_left_kind == StanceTuning.THREE_POINT
			or _stance_left_kind == StanceTuning.TWO_POINT) \
			and _stance_linger_s < STANCE_START_WINDOW_S and not controller.is_airborne() \
			and controller.get_speed() <= stance_tuning.break_speed_mps:
		# He has not moved yet: stay down, so a late start does not rise and drop back.
		_stance_linger_s += delta
		clip_kind = _stance_left_kind
	var clip_on := clip_kind != &""
	_stance_left_age_s = 0.0 if clip_on else _stance_left_age_s + delta
	if clip_on:
		var changed := not _stance_clip_on or clip_kind != _stance_left_kind
		_stance_clip_on = true
		_stance_left_kind = clip_kind
		if changed and animation_tree != null:
			if _stance_node != null:
				_stance_node.xfade_time = stance_tuning.clip_xfade_s
			animation_tree.set(STANCE_TRANSITION_PARAM, String(clip_kind))
	elif _stance_clip_on:
		_stance_clip_on = false
		if animation_tree != null:
			animation_tree.set(STANCE_TRANSITION_PARAM, "none")
	var drop_m := 0.0 if _has_stance_clip(stance_motion.kind()) else stance_motion.drop_m(stance_tuning)
	_stance_drop_pose = Transform3D(Basis.IDENTITY, Vector3(0.0, -drop_m, 0.0))


## The snap (#739): a center in his stance snaps the ball, a QB in the shotgun
## catches it on his upper body while his legs start the drop.
func _on_snap() -> void:
	if not _stance_clip_on:
		return
	if _stance_left_kind == StanceTuning.CENTER and _has_move_clip(CENTER_SNAP):
		# Its first frame is the stance's pose: cut to it, a blend would drag the feet.
		snap_air.start_snap()
		_stance_clip_on = false
		_stance_left_age_s = INF
		if animation_tree != null and _stance_node != null:
			_stance_node.xfade_time = 0.0
			animation_tree.set(STANCE_TRANSITION_PARAM, "none")
	elif _stance_left_kind == StanceTuning.QB_GUN:
		_start_snap_catch()


func _start_snap_catch() -> void:
	var ball := held_ball()
	if ball == null or is_left_handed_carrier() or animation_player == null \
			or not animation_player.has_animation(QB_CATCH_SNAP):
		return
	var arrival_s := ball.snap_arrival_s()
	if arrival_s <= 0.0:
		return
	var speed := SnapAirClips.catch_scale(arrival_s)
	if play_upper_body(QB_CATCH_SNAP, animation_player.get_animation(QB_CATCH_SNAP).length / speed):
		snap_air.catch_speed = speed
		snap_air.catch_age_s = 0.0


## Feeds SnapAirClips this frame and scrubs the clips it fits to gameplay times.
func _step_snap_air(delta: float) -> void:
	if controller == null:
		return
	var blocked := controller.carrier_moves.state == CarrierMoves.State.DIVE \
			or (tackle_motion != null and tackle_motion.is_active()) \
			or controller.is_wall_running() or controller.is_wall_catching()
	var kick_off := _wall_clip() != &""
	var gravity := controller.wall_moves.gravity_mps2 if controller.wall_moves != null else 0.0
	snap_air.step(delta, controller.is_airborne(), blocked, kick_off, controller.velocity.y, gravity,
			controller.global_position.y if controller.is_inside_tree() else 0.0, controller.get_speed(),
			_clip_length(JUMP_AIR), _clip_length(SWAT_LEAP), tuning.land_stand_max_mps,
			tuning.sprint_speed_mps)
	if animation_tree == null:
		return
	if snap_air.air != &"":
		animation_tree.set("parameters/%s_seek/seek_request" % snap_air.air,
				snap_air.air_time_s(_clip_length(snap_air.air)))
	if upper_body.active_clip() == QB_CATCH_SNAP:
		snap_air.catch_age_s += delta
		var ball := held_ball()
		# A throw, a pitch or a handoff takes the ball and the arms.
		if ball == null or ball.state != Ball.State.HELD or not _is_me(ball.holder) or is_winding_up():
			stop_upper_body()
		else:
			animation_tree.set(UpperBodyLayer.SEEK_PARAM, snap_air.catch_age_s * snap_air.catch_speed)


func _clip_length(clip_name: StringName) -> float:
	if animation_player == null or not animation_player.has_animation(clip_name):
		return 0.0
	return animation_player.get_animation(clip_name).length


## True while the center's snap clip shows (#739). Past the release a move off
## the spot ends it.
func _center_snapping() -> bool:
	return _has_move_clip(CENTER_SNAP) and snap_air.snap_age_s < _clip_play_s(CENTER_SNAP) \
			and (snap_air.snap_age_s < SnapAirClips.CENTER_SNAP_RELEASE_S
			or controller.get_speed() <= stance_tuning.break_speed_mps)


## The landing clip still showing (#739), or &"". After its hold the stick may drop it.
func _landing_clip() -> StringName:
	var clip := snap_air.land
	if clip == &"" or not _has_move_clip(clip):
		return &""
	var stick := false
	if clip == LAND_STAND:
		stick = controller.get_speed() > stance_tuning.break_speed_mps
	else:
		var movement := controller.movement
		stick = movement != null and (movement.input_released or movement.is_planting())
	if controller.carrier_moves != null and controller.carrier_moves.state in [
			CarrierMoves.State.JUKE, CarrierMoves.State.SPIN]:
		stick = true
	return clip if snap_air.landing_on(_clip_length(clip), stick, MIN_CLIP_SHARE) else &""


func _has_stance_clip(kind: StringName) -> bool:
	return _stance_clips_ready.get(kind, false)


## The start clip for a body running forward out of the stance it just left, or &"".
func _stance_start_clip() -> StringName:
	if _pre_snap or _stance_left_age_s > STANCE_START_WINDOW_S:
		return &""
	var flat := Vector3(controller.velocity.x, 0.0, controller.velocity.z)
	var yaw := controller.rotation.y
	if flat.length() < 0.001 or flat.normalized().dot(Vector3(sin(yaw), 0.0, cos(yaw))) < STANCE_START_FORWARD_DOT:
		return &""
	var clip: StringName = &""
	match _stance_left_kind:
		StanceTuning.THREE_POINT:
			clip = STANCE_START_THREE_POINT
		StanceTuning.TWO_POINT:
			clip = STANCE_START_TWO_POINT
	return clip if clip != &"" and _has_move_clip(clip) else &""


## The trick a Style throw uses (#388), from the target in the body's own axes
## (facing +Z, so the right hand is on the -X side): a target on the throwing
## hand's side is thrown through the legs, one across the body behind the back.
static func trick_for(aim_local: Vector3, left_handed: bool) -> Trick:
	var throwing_side := 1.0 if left_handed else -1.0
	return Trick.THROUGH_LEGS if aim_local.x * throwing_side >= 0.0 else Trick.BEHIND_BACK


func _on_throw_released(thrower: Node3D) -> void:
	if _is_me(thrower):
		_windup_age_s = INF
		_release_age_s = 0.0


func _on_throw_cancelled(thrower: Node3D) -> void:
	if _is_me(thrower):
		_windup_age_s = INF
		_release_age_s = INF
		_end_throw_clip()


## True while this body winds up a throw (the throw animation's first half).
func is_winding_up() -> bool:
	return _windup_age_s < INF


## True from the release until the follow-through has settled.
func is_following_through() -> bool:
	return _release_age_s < tuning.throw_follow_s


func _step_throw(delta: float) -> void:
	if _windup_age_s < INF:
		_windup_age_s += delta
	if _release_age_s < INF:
		_release_age_s += delta
	if not is_winding_up():
		_throw_start_yaw = 0.0
	var share := clampf(_windup_age_s / _windup_s, 0.0, 1.0) if is_winding_up() and _windup_s > 0.0 else 0.0
	var left := controller.player_data != null and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	if _throw_clip != &"" and not _throw_clip_running():
		_end_throw_clip()
	var clipped := _throw_clip != &""
	# An authored throw clip (#704) draws the arm and the body's coil itself: the code
	# keeps only the turn toward the target, and the bone-level throw motion rests.
	# On the run only a little of the turn is in the hips; the chest twist does the rest (#704).
	var max_turn := deg_to_rad(drop.throw_on_run_body_turn_deg) \
			if _throw_clip == QB_THROW_ON_RUN and drop != null else PI
	_throw_pose = throw_pose(share, _release_age_s, left, tuning, _aim_yaw, _trick, _throw_start_yaw,
			clipped, max_turn)
	if throw_motion != null:
		if clipped:
			throw_motion.step(false, 0.0, INF, left, tuning, _trick)
		else:
			throw_motion.step(is_winding_up(), share, _release_age_s, left, tuning, _trick)
	if clipped and animation_tree != null:
		var t := throw_clip_time(_windup_age_s, _windup_s, _release_age_s,
				float(THROW_CLIP_RELEASE_S.get(_throw_clip, 0.0)))
		var param := UpperBodyLayer.SEEK_PARAM if _throw_clip == QB_THROW_ON_RUN \
				else "parameters/%s_seek/seek_request" % _throw_clip
		animation_tree.set(param, t)
		if _throw_clip == QB_THROW_ON_RUN and _on_run_legs == QB_THROW_PLANT:
			animation_tree.set("parameters/%s_seek/seek_request" % QB_THROW_PLANT, t)
	if _pitch_age_s < INF:
		_pitch_age_s += delta
		if upper_body.active_clip() != _pitch_clip:
			_pitch_age_s = INF
		elif animation_tree != null:
			animation_tree.set(UpperBodyLayer.SEEK_PARAM, _pitch_start_s + _pitch_age_s)


## The throw pose about the hips (#263, #388): windup_share 0 to 1 through the
## windup, then seconds since the release (INF if none yet). In the first
## throw_plant_share of the windup the body plants and turns its front shoulder
## toward the target (aim_yaw, the yaw to it in the body's axes); the rest cocks
## the arm back with the elbow up by the ear (lean back, turn away from the
## throwing hand, roll). The release whips forward and follows through, settling
## over throw_follow_s. A Style `trick` swaps the cock: behind-the-back wraps the
## chest and rolls hard, through-the-legs folds forward. Identity when idle. A
## left-handed thrower is the mirror image.
static func throw_pose(windup_share: float, since_release_s: float, left_handed: bool,
		t: PlayerVisualTuning, aim_yaw := 0.0, trick := Trick.NONE, start_yaw := 0.0,
		clipped := false, clip_max_turn := PI) -> Transform3D:
	if clipped:
		return _clip_throw_turn(windup_share, since_release_s, t,
				clampf(aim_yaw, -clip_max_turn, clip_max_turn))
	# Turn the non-dominant (front) shoulder toward the target, offset by throw_shoulder_offset_deg
	# so whole-body yaw combines naturally with ThrowMotion's spine/head bone twist
	# without over-twisting. Release squares the chest through toward aim_yaw (#418).
	var shoulder_offset := deg_to_rad(t.throw_shoulder_offset_deg) if left_handed else -deg_to_rad(t.throw_shoulder_offset_deg)
	var shoulder_yaw := wrapf(aim_yaw + shoulder_offset, -PI, PI)
	var lean := 0.0
	var twist := 0.0
	var roll := 0.0
	var turn := 0.0
	if since_release_s < t.throw_follow_s:
		var u := clampf(since_release_s / t.throw_follow_s, 0.0, 1.0)
		var k := 1.0 - u
		lean = deg_to_rad(t.throw_follow_deg) * k
		# The chest swings through toward the target, half the windup's turn.
		twist = -deg_to_rad(t.throw_twist_deg) * k * 0.5
		var square := _smooth(u / 0.35)
		var settle := _smooth((u - 0.35) / 0.65)
		turn = lerp_angle(lerp_angle(shoulder_yaw, aim_yaw, square), 0.0, settle)
	elif windup_share > 0.0 or start_yaw != 0.0:
		var plant := _smooth(windup_share / t.throw_plant_share)
		var cock := _smooth((windup_share - t.throw_plant_share) / (1.0 - t.throw_plant_share))
		# A QB already set in his stance (#439) turns on from its yaw, not from square.
		turn = lerp_angle(start_yaw, shoulder_yaw, plant)
		match trick:
			Trick.BEHIND_BACK:
				lean = -deg_to_rad(t.throw_lean_back_deg) * 0.5 * cock
				twist = deg_to_rad(t.behind_back_twist_deg) * cock
				roll = deg_to_rad(t.behind_back_roll_deg) * cock
			Trick.THROUGH_LEGS:
				lean = deg_to_rad(t.through_legs_pitch_deg) * cock
			_:
				lean = -deg_to_rad(t.throw_lean_back_deg) * cock
				twist = deg_to_rad(t.throw_twist_deg) * cock
				roll = deg_to_rad(t.throw_cock_roll_deg) * cock
	else:
		return Transform3D.IDENTITY
	# Facing +Z, a positive turn about Y swings the chest toward the body's left:
	# a right-hander cocks the arm back by turning the other way, and rolls the
	# shoulders the other way too.
	if not left_handed:
		twist = -twist
		roll = -roll
	var basis := Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, lean) \
			* Basis(Vector3.UP, (turn - aim_yaw) + twist) * Basis(Vector3.BACK, roll)
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot)


## True while the QB's drop footwork is posed: from the snap to the last step.
func is_dropping_back() -> bool:
	return controller != null and controller.drop_steps > 0 and controller.drop_progress < 1.0 \
			and not is_winding_up() and not is_following_through()


## True while a pocket QB moves back against his upfield facing after the drop, or
## with no drop at all (#654): a human QB who took the stick, or a CPU QB drifting
## back. He backpedals with the dropback clip instead of moonwalking on the run clip.
func is_pocket_backpedaling() -> bool:
	if controller == null or not controller.is_pocket_locked() or is_winding_up() or is_following_through():
		return false
	var flat := Vector3(controller.velocity.x, 0.0, controller.velocity.z)
	if flat.length() < PlayerController.FACING_MIN_MPS:
		return false
	var yaw := controller.rotation.y
	var facing := Vector3(sin(yaw), 0.0, cos(yaw))
	return flat.normalized().dot(facing) < drop.backpedal_cos


## Footwork and the pocket stance (#439). The stance eases in once the QB is set
## and drops at once for a throw, whose windup carries on from its yaw. The coded
## footwork is the fallback for a model without the dropback clip: the mixer hook
## only poses it while that clip is not playing.
func _step_dropback(delta: float) -> void:
	var left := controller.player_data != null and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	if dropback_motion != null:
		var dropping := is_dropping_back()
		var backpedal := not dropping and is_pocket_backpedaling()
		# A backpedal with no drop on the play steps like a square 3-step drop.
		var steps := controller.drop_steps if controller.drop_steps > 0 or not backpedal else 3
		dropback_motion.step(delta, dropping or backpedal, steps, left, drop)
	var dropping_now := is_dropping_back()
	if _was_dropping and not dropping_now and controller.is_pocket_locked() and not is_winding_up():
		_drop_set_age_s = 0.0
	else:
		_drop_set_age_s += delta
	_was_dropping = dropping_now
	# The crossover clip (#704) carries its own turn to the throwing side, so the
	# stance yaw stays out while it plays (or the two would add up past 120 degrees);
	# the pocket shuffle is square to the line, so it stays out then too.
	var set_now := controller.pocket_set and not is_winding_up() and not is_following_through() \
			and not (_move_clip in [QB_DROPBACK, QB_POCKET_SHUFFLE_RIGHT, QB_POCKET_SHUFFLE_LEFT,
				QB_POCKET_SET, QB_DROP_SET, QB_SCRAMBLE_RUN, QB_POCKET_MOVE])
	if set_now:
		_stance_blend = minf(_stance_blend + delta / maxf(drop.stance_in_s, 0.001), 1.0)
	elif is_winding_up() or is_following_through():
		_stance_blend = 0.0
	else:
		_stance_blend = maxf(_stance_blend - delta / maxf(drop.stance_out_s, 0.001), 0.0)
	_stance_yaw = stance_yaw(_stance_blend, left, drop)
	_stance_pose = Transform3D(Basis(Vector3.UP, _stance_yaw), Vector3.ZERO)


## The pocket shuffle clip for this QB's run (#704), or &"": in the pocket, facing
## upfield, not scrambling or throwing, moving with at least shuffle_sin of his run
## sideways and not backpedaling. Right means toward his right hand side.
func pocket_shuffle_clip() -> StringName:
	if controller == null or not controller.is_pocket_locked() or controller.is_pocket_scrambling() \
			or is_winding_up() or is_following_through() or is_pocket_backpedaling():
		return &""
	return shuffle_clip_for(controller.velocity, controller.rotation.y, drop)


## The shuffle clip for a ground velocity and facing yaw (#704), or &"" when the run
## is too slow or not sideways enough. The body faces +Z, so its right is -X.
static func shuffle_clip_for(velocity: Vector3, yaw: float, d: QBDropTuning) -> StringName:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if d == null or speed < PlayerController.FACING_MIN_MPS:
		return &""
	var local := Basis(Vector3.UP, yaw).inverse() * flat
	if absf(local.x) / speed < d.shuffle_sin:
		return &""
	return QB_POCKET_SHUFFLE_RIGHT if local.x < 0.0 else QB_POCKET_SHUFFLE_LEFT


## The pocket clip for this QB (#704), or &"": set (standing in the pocket, not
## throwing) or scrambling behind the line with the ball still up.
func pocket_clip() -> StringName:
	# Before the snap he is in his pre-snap stance, not the pocket set (#704).
	if controller == null or _pre_snap or not controller.is_pocket_locked() or is_winding_up() \
			or is_following_through() or is_dropping_back():
		return &""
	var speed := controller.get_speed()
	if controller.is_pocket_scrambling():
		if speed < PlayerController.FACING_MIN_MPS:
			return &""
		# Turbo is a real run; without it he moves tall with short steps (#704).
		return QB_SCRAMBLE_RUN if controller.is_turbo_active() else QB_POCKET_MOVE
	return QB_POCKET_SET if speed < PlayerController.FACING_MIN_MPS else &""


## True while the plant out of the drop should show (#730): just dropped, still in
## the pocket, not scrambling or throwing.
func is_drop_setting() -> bool:
	# A push on the stick out of the drop is a run, not a plant.
	var settled := controller != null and (controller.get_speed() < PlayerController.FACING_MIN_MPS
			or controller.movement == null or controller.movement.input_released)
	return settled and _has_move_clip(QB_DROP_SET) \
			and _drop_set_age_s < _clip_play_s(QB_DROP_SET) and controller.is_pocket_locked() \
			and not controller.is_pocket_scrambling() and not is_winding_up() and not is_following_through()


## True while the clip on screen carries the ball tucked along the forearm (#704);
## the Ball draws itself there instead of out on the hand.
## Plays the pump-fake-bite clip when a defender bites (#754).
func play_pump_fake_bite(duration_s: float) -> void:
	tackling_clips.start_pump_fake_bite(duration_s)


func is_ball_tucked() -> bool:
	var carrier_loco_or_turn := (_move_clip == &"" or _move_clip == CarrierRunClips.TURN_IN_PLACE_LEFT_90 \
			or _move_clip == CarrierRunClips.TURN_IN_PLACE_RIGHT_90) and carrier_run.is_carrier_active()
	var tucked_loco := _move_clip == QB_SCRAMBLE_RUN or carrier_loco_or_turn \
			or CarrierMoveClips.is_carrier_move_clip(_move_clip) \
			or Style2Clips.is_style_ball_tucked(_move_clip) \
			or _tackle_clip == TacklingClips.TACKLE_WRAP_BEHIND_CARRIER
	return tucked_loco and not is_winding_up() and upper_body.active_clip() == &""


## True while a QB clip poses both his hands on the ball (#704): the drop, the
## pocket set, shuffle and move, and through a throw clip. Ball then draws the ball
## against his palm (the clips are made with it there) instead of on the hand bone.
func is_ball_in_palms() -> bool:
	if is_ball_tucked():
		return false
	# The snap's catch (#739): the ball is in his palms from the catch frame.
	if upper_body.active_clip() == QB_CATCH_SNAP:
		return snap_air.catch_age_s * snap_air.catch_speed >= SnapAirClips.QB_CATCH_S
	if _throw_clip != &"" or upper_body.active_clip() in [QB_THROW_ON_RUN, QB_PITCH_LATERAL]:
		return true
	# The pump fake, the back taking the handoff and a recovery are posed with the ball in the palm (#755).
	if upper_body.active_clip() in [BallPlayClips.QB_PUMP_FAKE, BallPlayClips.RB_TAKE_HANDOFF] \
			or BallPlayClips.is_recover_clip(_move_clip):
		return true
	# The ball-spin taunt holds the ball out on the open palm (issue #738, Decision 3),
	# so it is drawn there and spins about the palm normal while the clip plays.
	if upper_body.active_clip() == TAUNT_BALL_SPIN_CLIP and _taunt_age_s >= 0.0:
		return true
	return _move_clip in [QB_DROPBACK, QB_DROP_SET, QB_POCKET_SHUFFLE_RIGHT, QB_POCKET_SHUFFLE_LEFT, QB_POCKET_SET,
			QB_POCKET_MOVE]


## The ball-spin taunt's progress 0 to 1 while its upper-layer clip plays (#738),
## or -1.0 when it is not. Ball reads this to spin the drawn ball on the palm
## (Decision 3: the ball spins, not the body).
func ball_spin_progress() -> float:
	if _taunt_age_s < 0.0 or controller == null \
			or upper_body.active_clip() != TAUNT_BALL_SPIN_CLIP:
		return -1.0
	var length := maxf(controller.carrier_tuning.taunt_duration_s, 0.001)
	return clampf(_taunt_age_s / length, 0.0, 1.0)


## Full turns the ball-spin taunt spins the ball over the taunt (flair data, #738).
func ball_spin_turns() -> float:
	return flair.ball_spin_turns


## Seconds into the spike celebration while it plays (#738), or -1.0 when it is not.
## Ball draws the ball leaving the hand flair.spike_release_s seconds into this;
## possession never changes (Decision 1: visual only).
func spike_celebration_age_s() -> float:
	if _celebrate_age_s < 0.0 or _celebrate_kind != FlairPose.Celebration.SPIKE:
		return -1.0
	return _celebrate_age_s


## The spike's drawn release time, the same number the clip's release mark is
## placed at (flair.spike_release_s, #738).
func spike_release_s() -> float:
	return flair.spike_release_s


## The pocket run his legs keep under a throw on the run (#704), or &"" when he is
## not throwing on the run, has slowed to a stop or the clip is missing.
func throw_on_run_legs_clip() -> StringName:
	if _throw_clip != QB_THROW_ON_RUN or _on_run_legs == &"" or not _throw_clip_running() \
			or controller == null:
		return &""
	# The plant slows him almost to a stop, so its legs do not wait on his speed.
	if _on_run_legs != QB_THROW_PLANT and controller.get_speed() < PlayerController.FACING_MIN_MPS:
		return &""
	return _on_run_legs if _has_move_clip(_on_run_legs) else &""


## True while the clip on his legs plants its feet and wants them held to the turf
## (#704): the throw plant, whose body brakes from whatever speed he was running at,
## and the stance starts (#730), whose front foot stays down while the body speeds up.
func wants_foot_lock() -> bool:
	return throw_on_run_legs_clip() == QB_THROW_PLANT \
			or _move_clip == STANCE_START_THREE_POINT or _move_clip == STANCE_START_TWO_POINT \
			or _move_clip == LAND_STAND


## Playback speed of the scramble run at a ground speed (#704).
static func scramble_clip_scale(speed_mps: float, d: QBDropTuning) -> float:
	return clampf(speed_mps / d.scramble_clip_base_mps, d.scramble_min_scale, d.scramble_max_scale)


## Playback speed of the pocket move clip at a ground speed (#704).
static func pocket_move_clip_scale(speed_mps: float, d: QBDropTuning) -> float:
	return clampf(speed_mps / d.pocket_move_clip_base_mps, d.pocket_move_min_scale, d.pocket_move_max_scale)


## Playback speed of the shuffle clips at a ground speed (#704).
static func shuffle_clip_scale(speed_mps: float, d: QBDropTuning) -> float:
	return clampf(speed_mps / d.shuffle_clip_base_mps, d.shuffle_min_scale, d.shuffle_max_scale)


## Playback speed of the high-step taunt clip at a ground speed (#738): its steps
## keep pace with the taunting carrier between the visual tuning's time-scale
## bounds. The clip is authored at the taunt's run speed v_ref, which is
## top_speed_mps * (1 - taunt_speed_cost), the speed CarrierMoves taunts at.
static func high_step_clip_scale(speed_mps: float, movement_tuning: MovementTuning,
		carrier_tuning: CarrierMoveTuning, t: PlayerVisualTuning) -> float:
	if movement_tuning == null or carrier_tuning == null or t == null:
		return 1.0
	var v_ref := movement_tuning.top_speed_mps * (1.0 - carrier_tuning.taunt_speed_cost)
	if v_ref <= 0.0:
		return 1.0
	return clampf(speed_mps / v_ref, t.min_time_scale, t.max_time_scale)


## The chest's yaw in the pocket stance (#439): toward the throwing-arm sideline, so
## a right-hander's chest faces the right sideline with his left shoulder upfield.
## Facing +Z a positive turn swings toward the body's left, so a right-hander is
## negative and a left-hander is the mirror.
static func stance_yaw(blend: float, left_handed: bool, d: QBDropTuning) -> float:
	return deg_to_rad(d.stance_yaw_deg) * (1.0 if left_handed else -1.0) * blend


## The body's turn while an authored throw clip draws the throw (#704): toward the
## target over the windup's plant share, held through the release, and back to the
## controller's facing over the follow-through. The clip carries the coil, the lean
## and the stance turn itself.
static func _clip_throw_turn(windup_share: float, since_release_s: float, t: PlayerVisualTuning,
		aim_yaw: float) -> Transform3D:
	var turn := 0.0
	if since_release_s < t.throw_follow_s:
		turn = aim_yaw * (1.0 - _smooth((since_release_s / t.throw_follow_s - 0.35) / 0.65))
	elif windup_share > 0.0:
		turn = aim_yaw * _smooth(windup_share / maxf(t.throw_plant_share, 0.001))
	if is_zero_approx(turn):
		return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)


static func _smooth(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Works out the wall run and spring pose. step_motion() then writes it, composed
## with the run motion, on top of the model's rest transform.
func _apply_wall_pose() -> void:
	_wall_pose = Transform3D.IDENTITY
	# The authored wall run and kick-off carry their own lean and step bob (#517).
	if _wall_clip() != &"":
		return
	if controller.is_wall_running():
		var away := controller.global_basis.inverse() * controller.wall_moves.wall_normal
		_wall_pose = wall_run_pose(away, controller.wall_moves.wall_run_time(), tuning)
	elif spring_age_s < tuning.spring_s:
		var away := controller.global_basis.inverse() * _spring_wall_normal
		_wall_pose = spring_pose(spring_age_s, tuning, away)


## A wall or fence hit (#551): start the reaction if it is hard enough and not too soon
## after the last one. Visual only; the controller's movement is untouched.
func _on_wall_impact(impact_mps: float, wall_normal: Vector3, is_fence: bool) -> void:
	var scale := WallReactPose.strength(impact_mps, wall_react)
	if scale <= 0.0 or _since_react_s < wall_react.duration_s + wall_react.cooldown_s:
		return
	_react_age_s = 0.0
	_since_react_s = 0.0
	_react_scale = scale
	_react_kind = WallReactPose.Kind.FENCE if is_fence else WallReactPose.Kind.WALL
	_react_normal = wall_normal
	var away := controller.global_basis.inverse() * wall_normal
	var clip := WallBounceClip.clip_for(is_fence, away, is_left_handed_carrier())
	if _flat_speed() > wall_react.clip_max_speed_mps:
		clip = &""  # still moving: the clip's planted feet would skate (#756 review)
	_react_clip = clip if clip != &"" and _has_move_clip(clip) else &""
	_react_restart = _react_clip != &""


func _step_wall_react(delta: float) -> void:
	_since_react_s += delta
	_react_pose = Transform3D.IDENTITY
	if _react_age_s >= wall_react.duration_s:
		_react_clip = &""
		return
	_react_age_s += delta
	if _react_clip != &"":
		if _has_move_clip(_react_clip) and _wall_clip() == &"" \
				and _flat_speed() <= wall_react.clip_max_speed_mps:
			# The authored bounce clip carries the whole reaction; skip the coded pose.
			return
		# Still moving, or the clip is gone: drop it and let the coded pose finish.
		_react_clip = &""
	var away := controller.global_basis.inverse() * _react_normal
	_react_pose = WallReactPose.pose(_react_kind, _react_age_s / wall_react.duration_s,
			_react_scale, away, wall_react, tuning.pivot_height_m)


## True while a wall or fence reaction is playing.
func is_in_wall_react() -> bool:
	return _react_age_s < wall_react.duration_s


## The body's real planar speed. get_speed() stays high while pushing into a wall,
## so the clip speed gate reads the actual velocity instead (#756 review).
func _flat_speed() -> float:
	if controller == null:
		return 0.0
	var v := controller.velocity
	return Vector2(v.x, v.z).length()


func _on_wall_jumped() -> void:
	spring_age_s = 0.0
	if controller != null:
		_spring_wall_normal = controller.wall_moves.wall_normal


## Pose while wall running: the body leans out from the wall (away_local is the
## wall's normal in the body's own axes, pointing away from the wall) with the
## feet planted on it, bobs once per quick step and rolls side to side as the
## knees drive up the wall (#392).
static func wall_run_pose(away_local: Vector3, run_time_s: float, t: PlayerVisualTuning) -> Transform3D:
	var lean_to := Vector3(away_local.x, 0.0, away_local.z)
	var basis := Basis.IDENTITY
	if lean_to.length_squared() > 0.000001:
		var axis := Vector3.UP.cross(lean_to.normalized())
		basis = Basis(axis, deg_to_rad(t.wall_lean_deg))
	var phase := run_time_s * t.wall_step_hz * PI
	basis = basis * Basis(Vector3.BACK, deg_to_rad(t.wall_knee_roll_deg) * sin(phase))
	return Transform3D(basis, Vector3.UP * (absf(sin(phase)) * t.wall_step_bob_m))


## Pose just after the spring off the wall: stretched up, settling back to 1.
## With away_local (the wall's normal in the body's axes, #392) it is a one-foot
## kick-off: the body tips and shifts away from the wall as the foot pushes off,
## and settles over spring_s.
static func spring_pose(age_s: float, t: PlayerVisualTuning, away_local := Vector3.ZERO) -> Transform3D:
	var left := clampf(1.0 - age_s / t.spring_s, 0.0, 1.0)
	var basis := Basis.IDENTITY.scaled(Vector3(1.0, 1.0 + t.spring_stretch * left, 1.0))
	var shift := Vector3.ZERO
	var away := Vector3(away_local.x, 0.0, away_local.z)
	if away.length_squared() > 0.000001:
		away = away.normalized()
		var kick := left * left
		basis = Basis(Vector3.UP.cross(away), deg_to_rad(t.spring_kick_deg) * kick) * basis
		shift = away * t.spring_kick_m * kick
	return Transform3D(basis, shift)


## Sets how wide this body stands side to side (1.0 = the model as built) and its whole size
## (#888). Width alone keeps height, depth and limb length, so the stride and the ball seat
## keep their numbers (a deeper body skates); the whole size is matched in apply().
func set_build(width: float, size: float = 1.0) -> void:
	build_width = width
	body_scale = size
	if not is_node_ready():
		return  # _ready() applies it
	_rest = _rest_unbuilt * _build_transform()


func _build_transform() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(build_width * body_scale, body_scale, body_scale)), Vector3.ZERO)


## Sends one frame of state to the animation tree. Public so tests can drive it.
func _stop_or_cut_clip_on() -> bool:
	return _move_clip == RUN_STOP or _move_clip == PLANT_CUT_LEFT or _move_clip == PLANT_CUT_RIGHT


## A positive `delta` (seconds) lets the blend follow a fast speed change no quicker
## than `blend_slew_mps2`: a reversal drops the body from a sprint to a standstill
## in two frames, and the legs would otherwise jump poses on the second one (#759).
func apply(speed_mps: float, airborne: bool, down: bool, delta: float = 0.0) -> void:
	# A body drawn bigger (#888) takes longer strides: it plays the gait of the speed it would
	# run at the model's own size, so its planted feet keep pace with the ground.
	var speed := (0.0 if down else maxf(speed_mps, 0.0)) / maxf(body_scale, 0.01)
	if delta > 0.0 and _stop_or_cut_clip_on():
		# The stop or cut clip covers the legs. For the crossfade the run legs stay as
		# they are, so a hard stop does not swap the sprint legs for jog legs under it;
		# once the clip has faded in the blend goes straight to the speed unseen (#759).
		if _move_clip_age_s > MOVE_XFADE_S:
			blend_position = speed
	elif delta > 0.0 and tuning.blend_slew_mps2 > 0.0 and not down:
		blend_position = move_toward(blend_position, speed, tuning.blend_slew_mps2 * delta)
	else:
		blend_position = speed
	speed = blend_position
	time_scale = 0.0 if airborne else scale_for_speed(speed, tuning)
	if speed > 0.0 and not airborne and run_style != null:
		# The style's cadence nudges the stride rate (heavy steps slower, agile
		# faster), inside the same limits as the speed match.
		time_scale = clampf(time_scale * run_style.cadence_scale, tuning.min_time_scale, tuning.max_time_scale)
	if animation_tree != null:
		animation_tree.set(BLEND_PARAM, blend_position)
		animation_tree.set(CARRIER_SPACE_PARAM, blend_position)
		animation_tree.set(SCALE_PARAM, time_scale)


## Moves the run motion one step: lean from speed and acceleration, roll into a
## turn from the turn rate (radians per second, positive turning left), and a
## stride bounce and shoulder twist that follow the clip's pace. All of it
## builds up fast and settles slower, and eases to nothing standing, in the air
## or diving. Public so tests can drive it.
func step_motion(delta: float, speed_mps: float, yaw_rate: float, airborne: bool, down: bool) -> void:
	var style := run_style if run_style != null else tuning.balanced_style
	if delta <= 0.0 or style == null:
		return
	var moving := not airborne and not down
	var speed_share := clampf(speed_mps / tuning.sprint_speed_mps, 0.0, 1.0) if moving else 0.0
	var accel := (speed_mps - _last_speed) / delta if moving else 0.0
	_last_speed = speed_mps
	var max_lean := deg_to_rad(style.max_lean_deg)
	var lean_goal := clampf(deg_to_rad(style.lean_deg_at_sprint) * speed_share \
			+ deg_to_rad(style.accel_lean_deg_per_mps2) * accel, -max_lean * 0.5, max_lean)
	var max_bank := deg_to_rad(style.max_bank_deg)
	var bank_goal := clampf(-yaw_rate * deg_to_rad(style.bank_deg_per_rad_s) * speed_share,
			-max_bank, max_bank)
	lean_rad = _ease(lean_rad, lean_goal, delta)
	bank_rad = _ease(bank_rad, bank_goal, delta)
	_amplitude = _ease(_amplitude, speed_share, delta)
	if moving:
		_stride_phase = fposmod(_stride_phase + TAU * tuning.stride_hz * maxf(time_scale, 0.0) * delta, TAU * 2.0)
	bob_m = style.bob_m * _amplitude * 0.5 * (1.0 - cos(_stride_phase))
	sway_rad = deg_to_rad(style.sway_deg) * _amplitude * sin(_stride_phase * 0.5)
	_write_transform()


## The run style for an archetype (a PlayerData.Archetype value; -1 for a body
## with no player data): heavy, agile, or balanced for everyone else.
static func style_for(archetype: int, t: PlayerVisualTuning) -> RunStyleTuning:
	if archetype >= 0 and t.heavy_archetypes.has(archetype):
		return t.heavy_style
	if archetype >= 0 and t.agile_archetypes.has(archetype):
		return t.agile_style
	return t.balanced_style


## Playback rate that keeps planted feet still at this ground speed. Idle plays at
## normal rate; the faster the player runs, the more the rate follows speed.
static func scale_for_speed(speed_mps: float, t: PlayerVisualTuning) -> float:
	if speed_mps <= 0.0:
		return 1.0
	var reference := t.jog_speed_mps
	var run_share := clampf(speed_mps / t.jog_speed_mps, 0.0, 1.0)
	if speed_mps > t.jog_speed_mps:
		var sprint_share := clampf((speed_mps - t.jog_speed_mps) / (t.sprint_speed_mps - t.jog_speed_mps), 0.0, 1.0)
		reference = lerpf(t.jog_speed_mps, t.sprint_speed_mps, sprint_share)
		run_share = 1.0
	var matched := clampf(speed_mps / reference, t.min_time_scale, t.max_time_scale)
	return lerpf(1.0, matched, run_share)


## Picks the run style from the controller's player data, and swaps the sprint
## clip in the tree when the style names one the model has.
func _refresh_style() -> void:
	var data := controller.player_data if controller != null else null
	run_style = style_for(data.archetype if data != null else -1, tuning)
	var wanted := SPRINT
	if run_style != null and run_style.sprint_clip != &"" and animation_player != null \
			and animation_player.has_animation(run_style.sprint_clip):
		wanted = run_style.sprint_clip
	if wanted != _sprint_clip:
		_sprint_clip = wanted
		if animation_tree != null:
			animation_tree.tree_root = _build_tree()
			_move_clip = &""
			_tackle_clip = &""
			_init_tree_params()
			_sync_tackle_clip()
			_sync_move_clip()


## Turn rate of the body's facing in radians per second, leaving out a carrier
## move's spin (a spin is not a cut).
func _yaw_rate(delta: float) -> float:
	var yaw := controller.rotation.y - controller.carrier_moves.spin_angle()
	var rate := 0.0
	if _has_yaw and delta > 0.0:
		rate = wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw
	_has_yaw = true
	return rate


## Eases toward a goal: fast when the value grows, slower when it settles.
func _ease(current: float, goal: float, delta: float) -> float:
	var hz := tuning.motion_attack_hz if absf(goal) > absf(current) else tuning.motion_release_hz
	return lerpf(current, goal, 1.0 - exp(-hz * delta))


func _step_plant(delta: float) -> void:
	var planting := controller != null and controller.movement != null and controller.movement.is_planting()
	if planting:
		_plant_sign = controller.movement.plant_turn_sign()
	_plant_blend = _ease(_plant_blend, 1.0 if planting else 0.0, delta)
	if not planting and _plant_blend < 0.01:
		_plant_blend = 0.0
	_plant_pose = plant_pose(_plant_blend, _plant_sign, tuning.pivot_height_m)


## Procedural foot-plant pose when cutting sharply (>90°): drops hips slightly
## to load the legs and leans into the cut direction.
static func plant_pose(blend: float, turn_sign: float, pivot_height_m: float) -> Transform3D:
	var k := clampf(blend, 0.0, 1.0)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var basis := Basis.from_euler(Vector3(deg_to_rad(12.0) * k, 0.0, deg_to_rad(-14.0) * turn_sign * k))
	var pivot := Vector3(0.0, pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, -0.16 * k, 0.0))


## Immediately clears any active tackle or downed pose back to standing (#421).
func reset_tackle_motion() -> void:
	if tackle_motion != null:
		tackle_motion.reset()
	_sync_tackle_clip()
	if _action in [Action.TACKLE, Action.BIG_HIT, Action.DIVE_TACKLE, Action.HIT_REACT, Action.BIG_HIT_REACT]:
		_action = Action.NONE
		_action_age_s = INF
		_action_pose = Transform3D.IDENTITY
	_write_transform()


## Leans and rolls about the hips, twists the shoulders and bounces the body,
## then puts the wall pose (#259) and the model's rest transform around it.
func _write_transform() -> void:
	var rotation_basis := Basis.from_euler(Vector3(lean_rad, sway_rad, bank_rad))
	var pivot := Vector3(0.0, tuning.pivot_height_m, 0.0)
	var motion := Transform3D(rotation_basis, pivot - rotation_basis * pivot + Vector3(0.0, bob_m, 0.0))
	var carrier_pose := carrier_motion.body_transform(tuning.pivot_height_m) if carrier_motion != null \
			and not _is_carrier_procedural_suppressed() \
			else Transform3D.IDENTITY
	if CarrierMoveClips.is_juke_hop(_move_clip) and carrier_motion != null:
		# Keep the controller's juke_hop_lift_m height while the hop clip owns the bones (#753).
		var lift_y := maxf((carrier_motion.current[CarrierPose.Channel.SHIFT] as Vector3).y, 0.0)
		carrier_pose = Transform3D(Basis.IDENTITY, Vector3(0.0, lift_y, 0.0))
	var tackle_pose := tackle_motion.body_transform(tuning.pivot_height_m) if tackle_motion != null \
			else Transform3D.IDENTITY
	var action_pose := _action_pose
	if (tackle_motion != null and tackle_motion.is_active() \
			and _action in [Action.TACKLE, Action.BIG_HIT, Action.DIVE_TACKLE, Action.HIT_REACT, Action.BIG_HIT_REACT]) \
			or _move_clip == TacklingClips.TACKLE_LUNGE_WRAP \
			or _move_clip == TacklingClips.TACKLE_LUNGE_BIG_HIT:
		action_pose = Transform3D.IDENTITY
	# The SpinMove clip carries the full 360 on Hips; cancel the controller's spin_angle()
	# so the visual does not spin twice (#578).
	var spin_undo := Transform3D(Basis(Vector3.UP, -controller.carrier_moves.spin_angle()), Vector3.ZERO) \
			if (_move_clip == SPIN_MOVE or _move_clip == Style2Clips.STYLE_SPIN) \
			and controller != null and controller.carrier_moves != null \
			else Transform3D.IDENTITY
	# The authored cut carries its own crouch and lean (#630).
	var plant_pose_now := Transform3D.IDENTITY if _move_clip == PLANT_CUT_LEFT or _move_clip == PLANT_CUT_RIGHT \
			else _plant_pose
	transform = spin_undo * _wall_pose * _react_pose * _stance_pose * _stance_drop_pose * _throw_pose * action_pose * _line_pose * _flair_pose * plant_pose_now * carrier_pose * tackle_pose * motion * _rest


func _init_tree_params() -> void:
	animation_tree.set(BLEND_PARAM, blend_position)
	animation_tree.set(CARRIER_SPACE_PARAM, blend_position)
	animation_tree.set(CARRIER_BLEND_PARAM, carrier_run.carrier_blend)
	animation_tree.set(MOVE_TRANSITION_PARAM, "locomotion")
	for clip_name: StringName in MOVE_CLIPS:
		animation_tree.set(_scale_param(clip_name), _clip_scale(clip_name))
	animation_tree.set(DROPBACK_SCALE_PARAM, 1.0)
	animation_tree.set(TACKLE_TRANSITION_PARAM, "locomotion")
	animation_tree.set(STANCE_TRANSITION_PARAM, String(_stance_left_kind) if _stance_clip_on else "none")


## The jog and the sprint run at different cadences, so blended pose by pose their
## legs are out of step and the planted foot skates (about 2 m/s at 5 m/s, #759).
## Each clip is held pure until just short of the middle of the gap and the two
## swap over `gait_blend_width_mps` there, so the legs are only mixed for a moment.
func _add_gait_hold(space: AnimationNodeBlendSpace1D, jog: AnimationNode, sprint: AnimationNode) -> void:
	var half := tuning.gait_blend_width_mps * 0.5
	if half <= 0.0:
		return
	var mid := (tuning.jog_speed_mps + tuning.sprint_speed_mps) * 0.5
	space.add_blend_point(jog, mid - half, -1, &"jog_hold")
	space.add_blend_point(sprint, mid + half, -1, &"sprint_hold")


func _build_tree() -> AnimationNodeBlendTree:
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = tuning.sprint_speed_mps
	space.snap = 0.01
	space.add_blend_point(_clip(IDLE), 0.0, -1, IDLE)
	space.add_blend_point(_clip(JOG), tuning.jog_speed_mps, -1, JOG)
	_add_gait_hold(space, _clip(JOG), _clip(_sprint_clip))
	space.add_blend_point(_clip(_sprint_clip), tuning.sprint_speed_mps, -1, SPRINT)
	var carrier_space := AnimationNodeBlendSpace1D.new()
	carrier_space.min_space = 0.0
	carrier_space.max_space = tuning.sprint_speed_mps
	carrier_space.snap = 0.01
	carrier_space.add_blend_point(_clip(CarrierRunClips.CARRIER_IDLE if _has_move_clip(CarrierRunClips.CARRIER_IDLE) else IDLE), 0.0, -1, CarrierRunClips.CARRIER_IDLE)
	carrier_space.add_blend_point(_clip(CarrierRunClips.CARRIER_JOG if _has_move_clip(CarrierRunClips.CARRIER_JOG) else JOG), tuning.jog_speed_mps, -1, CarrierRunClips.CARRIER_JOG)
	_add_gait_hold(carrier_space,
			_clip(CarrierRunClips.CARRIER_JOG if _has_move_clip(CarrierRunClips.CARRIER_JOG) else JOG),
			_clip(CarrierRunClips.CARRIER_SPRINT if _has_move_clip(CarrierRunClips.CARRIER_SPRINT) else _sprint_clip))
	carrier_space.add_blend_point(_clip(CarrierRunClips.CARRIER_SPRINT if _has_move_clip(CarrierRunClips.CARRIER_SPRINT) else _sprint_clip), tuning.sprint_speed_mps, -1, CarrierRunClips.CARRIER_SPRINT)
	var locomotion_blend := AnimationNodeBlend2.new()
	var scale_node := AnimationNodeTimeScale.new()
	var move_node := AnimationNodeTransition.new()
	move_node.xfade_time = MOVE_XFADE_S
	move_node.allow_transition_to_self = true
	move_node.input_count = 1 + MOVE_CLIPS.size()
	move_node.set_input_name(0, &"locomotion")
	var move_index := 1
	for clip_name: StringName in MOVE_CLIPS:
		move_node.set_input_name(move_index, clip_name)
		move_index += 1
	var tackle_node := AnimationNodeTransition.new()
	tackle_node.xfade_time = 0.06
	tackle_node.allow_transition_to_self = true
	tackle_node.input_count = 3 + TACKLE_CLIPS.size()
	tackle_node.set_input_name(0, &"locomotion")
	tackle_node.set_input_name(1, TACKLE_WRAP_DEFENDER)
	tackle_node.set_input_name(2, TACKLE_WRAP_CARRIER)
	var tackle_index := 3
	for clip_name: StringName in TACKLE_CLIPS:
		tackle_node.set_input_name(tackle_index, clip_name)
		tackle_index += 1
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"locomotion", space)
	root.add_node(&"carrier_locomotion", carrier_space)
	root.add_node(&"locomotion_blend", locomotion_blend)
	root.add_node(&"time_scale", scale_node)
	for clip_name: StringName in MOVE_CLIPS:
		root.add_node(StringName("%s_clip" % clip_name), _clip(clip_name))
		root.add_node(StringName("%s_scale" % clip_name), AnimationNodeTimeScale.new())
		if _has_seek(clip_name):
			root.add_node(StringName("%s_seek" % clip_name), AnimationNodeTimeSeek.new())
	root.add_node(&"move", move_node)
	root.add_node(&"tackle_wrap_defender_clip", _clip(TACKLE_WRAP_DEFENDER))
	root.add_node(&"tackle_wrap_carrier_clip", _clip(TACKLE_WRAP_CARRIER))
	for clip_name: StringName in TACKLE_CLIPS:
		root.add_node(StringName("%s_clip" % clip_name), _clip(clip_name))
	root.add_node(&"tackle", tackle_node)
	var stance_node := AnimationNodeTransition.new()
	stance_node.xfade_time = stance_tuning.clip_xfade_s
	stance_node.allow_transition_to_self = true
	stance_node.input_count = 1 + STANCE_CLIPS.size()
	stance_node.set_input_name(0, &"none")
	var stance_index := 1
	for kind: StringName in STANCE_CLIPS:
		var stance_clip: StringName = STANCE_CLIPS[kind].clip
		stance_node.set_input_name(stance_index, kind)
		root.add_node(StringName("%s_clip" % stance_clip), _clip(stance_clip))
		stance_index += 1
	root.add_node(&"stance", stance_node)
	_move_node = move_node
	_stance_node = stance_node
	root.connect_node(&"locomotion_blend", 0, &"locomotion")
	root.connect_node(&"locomotion_blend", 1, &"carrier_locomotion")
	root.connect_node(&"time_scale", 0, &"locomotion_blend")
	move_index = 1
	for clip_name: StringName in MOVE_CLIPS:
		if _has_seek(clip_name):
			# A throw clip is scrubbed to its windup through a seek node (#704).
			root.connect_node(StringName("%s_seek" % clip_name), 0, StringName("%s_clip" % clip_name))
			root.connect_node(StringName("%s_scale" % clip_name), 0, StringName("%s_seek" % clip_name))
		else:
			root.connect_node(StringName("%s_scale" % clip_name), 0, StringName("%s_clip" % clip_name))
		root.connect_node(&"move", move_index, StringName("%s_scale" % clip_name))
		move_index += 1
	root.connect_node(&"move", 0, &"time_scale")
	root.connect_node(&"tackle", 0, &"move")
	root.connect_node(&"tackle", 1, &"tackle_wrap_defender_clip")
	root.connect_node(&"tackle", 2, &"tackle_wrap_carrier_clip")
	tackle_index = 3
	for clip_name: StringName in TACKLE_CLIPS:
		root.connect_node(&"tackle", tackle_index, StringName("%s_clip" % clip_name))
		tackle_index += 1
	root.connect_node(&"stance", 0, &"tackle")
	stance_index = 1
	for kind: StringName in STANCE_CLIPS:
		root.connect_node(&"stance", stance_index, StringName("%s_clip" % STANCE_CLIPS[kind].clip))
		stance_index += 1
	_add_upper_body_nodes(root)
	root.connect_node(&"upper_body", 0, &"stance")
	root.connect_node(&"output", 0, &"upper_body")
	return root


## The upper-body layer's nodes (#549): a one-shot node filtered to the spine subtree
## (input 0 is the run, stance and tackle result, input 1 the layer clip), fed by a
## clip selector with one input per layer clip. The legs keep input 0 whatever plays.
func _add_upper_body_nodes(root: AnimationNodeBlendTree) -> void:
	var select := AnimationNodeTransition.new()
	select.xfade_time = 0.0
	select.allow_transition_to_self = true
	var names := UpperBodyLayer.clip_names()
	select.input_count = names.size()
	for i in names.size():
		select.set_input_name(i, names[i])
		root.add_node(StringName("upper_%s_clip" % names[i]), _clip(names[i]))
	root.add_node(UpperBodyLayer.CLIP_SELECT_NODE, select)
	for i in names.size():
		root.connect_node(UpperBodyLayer.CLIP_SELECT_NODE, i, StringName("upper_%s_clip" % names[i]))
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = upper_body_tuning.fade_in_s
	shot.fadeout_time = upper_body_tuning.fade_out_s
	shot.filter_enabled = true
	for path in UpperBodyLayer.filter_paths(find_child("Skeleton3D", true, false) as Skeleton3D,
			_skeleton_path(), upper_body_tuning.root_bone):
		shot.set_filter_path(NodePath(path), true)
	root.add_node(UpperBodyLayer.NODE, shot)
	root.add_node(UpperBodyLayer.SEEK_NODE, AnimationNodeTimeSeek.new())
	root.connect_node(UpperBodyLayer.SEEK_NODE, 0, UpperBodyLayer.CLIP_SELECT_NODE)
	root.connect_node(UpperBodyLayer.NODE, 1, UpperBodyLayer.SEEK_NODE)


## The skeleton's path from the animation player's root node, e.g. "Armature/Skeleton3D".
func _skeleton_path() -> String:
	var skeleton := find_child("Skeleton3D", true, false) as Skeleton3D
	var root := animation_player.get_node_or_null(animation_player.root_node) if animation_player != null else null
	if skeleton == null or root == null:
		return ""
	return String(root.get_path_to(skeleton))


## Adds the upper-body layer's clips to the player's library, retargeted to this
## model's skeleton. A missing clip file just leaves that clip out.
func _ensure_upper_body_clips(force_refresh := false) -> void:
	_upper_body_ready = false
	var path := _skeleton_path()
	if path == "":
		return
	var lib := animation_player.get_animation_library(&"")
	if lib == null:
		lib = AnimationLibrary.new()
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	elif not _owns_anim_library:
		lib = lib.duplicate() as AnimationLibrary
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	_upper_body_ready = true
	var mirror := is_left_handed_carrier() and bone_mirror_table != null
	_upper_clips_mirrored = mirror
	for clip_name in UpperBodyLayer.clip_names():
		var optional: bool = UpperBodyLayer.CLIPS[clip_name].has("path")
		if lib.has_animation(clip_name) and not force_refresh:
			continue
		var anim := UpperBodyLayer.load_clip(clip_name, path, bone_mirror_table if mirror else null)
		if anim == null:
			# A batch-2 clip that is not in the project yet is just left out (#737).
			if not optional:
				_upper_body_ready = false
			continue
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, anim)


## Plays a layer clip (one of UpperBodyLayer.CLIPS) on the upper body while the legs
## keep running. Restarts it if it is already playing. False when the layer is not
## set up or the clip is unknown. Public so later throw and stiff-arm hooks and tests
## can drive it. `play_s` overrides how long the layer holds the clip, for a clip
## scrubbed to a gameplay time (a throw fitted to its windup, #704).
func play_upper_body(clip_name: StringName, play_s := -1.0) -> bool:
	if animation_tree == null or not _upper_body_ready or not animation_player.has_animation(clip_name):
		return false
	var length := animation_player.get_animation(clip_name).length if play_s < 0.0 else play_s
	if not upper_body.play(clip_name, length):
		return false
	# A quick clip (the strip's chop) would be over inside the usual fade-in.
	var shot := (animation_tree.tree_root as AnimationNodeBlendTree).get_node(UpperBodyLayer.NODE) \
			as AnimationNodeOneShot if animation_tree.tree_root is AnimationNodeBlendTree else null
	if shot != null:
		shot.fadein_time = upper_body_tuning.quick_fade_in_s \
				if UpperBodyLayer.CLIPS[clip_name].get("quick_fade", false) else upper_body_tuning.fade_in_s
	animation_tree.set(UpperBodyLayer.CLIP_PARAM, String(clip_name))
	animation_tree.set(UpperBodyLayer.ONE_SHOT_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true


## Drops the layer clip, fading it out.
func stop_upper_body() -> void:
	upper_body.stop()
	if animation_tree != null:
		animation_tree.set(UpperBodyLayer.ONE_SHOT_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func _step_upper_body(delta: float) -> void:
	upper_body.step(delta)
	if _upper_body_ready and (is_left_handed_carrier() and bone_mirror_table != null) != _upper_clips_mirrored \
			and not upper_body.is_playing():
		_ensure_upper_body_clips(true)
	if controller == null or not _upper_body_ready:
		return
	# A throw takes the arms from a pump fake (#755).
	if upper_body.active_clip() == BallPlayClips.QB_PUMP_FAKE \
			and (held_ball() == null or held_ball().is_winding_up()):
		stop_upper_body()
	if controller.carrier_moves != null:
		var move_state := controller.carrier_moves.state
		if move_state == CarrierMoves.State.STIFF_ARM and _last_carrier_move_state != CarrierMoves.State.STIFF_ARM:
			# The style stiff arm has its own clip (#745); without it the plain one plays.
			var style_arm := carrier_motion != null \
					and carrier_motion.motion == CarrierMotion.Motion.STYLE_STIFF_ARM
			if not (style_arm and play_upper_body(STYLE_STIFF_ARM)):
				play_upper_body(&"stiff_arm")
		elif move_state == CarrierMoves.State.JUKE and _last_carrier_move_state != CarrierMoves.State.JUKE:
			if _last_juke_side != 0 and controller.carrier_moves.juke_side != _last_juke_side:
				play_upper_body(&"ball_switch_hands")
			_last_juke_side = controller.carrier_moves.juke_side
		_last_carrier_move_state = move_state
	if not controller.pass_incoming():
		_catch_hands_played = false
		return
	if _catch_hands_played or controller.is_wall_catching() \
			or controller.carrier_moves.state == CarrierMoves.State.DIVE \
			or (tackle_motion != null and tackle_motion.is_active()):
		return
	var ball := controller.incoming_ball
	var left := ball.flight_time_left()
	var landing := ball.position_in(left)
	var gap := Vector2(landing.x - controller.global_position.x, landing.z - controller.global_position.z)
	try_start_catch_hands(left, gap.length())


## Switches the reach on or off at run time (it is off at once, no blend).
func set_catch_reach_enabled(on: bool) -> void:
	catch_reach_tuning.enabled = on
	if not on and catch_reach != null:
		catch_reach.weight = 0.0


## Whether the hands should reach for the pass in the air right now: the arms are
## free (no wall catch, dive, tackle clip or other upper-body clip) and it is about
## to arrive close to this body.
func _catch_reach_wanted() -> bool:
	if controller == null or not controller.pass_incoming() or controller.is_wall_catching() \
			or controller.carrier_moves.state == CarrierMoves.State.DIVE \
			or (tackle_motion != null and tackle_motion.is_active()):
		return false
	var ball := controller.incoming_ball
	var left := ball.flight_time_left()
	var landing := ball.position_in(left)
	var gap := Vector2(landing.x - controller.global_position.x, landing.z - controller.global_position.z)
	return CatchReach.should_reach(left, gap.length(), upper_body.active_clip(), catch_reach_tuning)


func _step_catch_reach(delta: float) -> void:
	if catch_reach == null or not catch_reach_tuning.enabled:
		return
	var want := _catch_reach_wanted()
	var ball_pos := controller.incoming_ball.global_position if want else Vector3.ZERO
	catch_reach.step(delta, want, ball_pos, global_basis)


## Eases the torso twist (#714). A dive or a tackle owns the whole body, so the
## twist blends out under them and comes back after.
func _step_torso_twist(delta: float) -> void:
	if torso_twist == null:
		return
	var suppressed := controller.carrier_moves.state == CarrierMoves.State.DIVE \
			or (tackle_motion != null and tackle_motion.is_active())
	_aim_pocket_twist()
	torso_twist.step(delta, global_basis, suppressed)


## #704: a pocket QB who has turned to his run keeps his chest and eyes upfield,
## ready to throw, while his legs run. A throw or crossing the line lets it go.
func _aim_pocket_twist() -> void:
	# Handing off, his chest turns to the back (#755).
	if upper_body.active_clip() == BallPlayClips.QB_HANDOFF and _handoff_dir.length_squared() > 0.0001:
		torso_twist.look_toward(_handoff_dir)
		torso_twist.set_weight(1.0)
		_pocket_twist_on = true
		return
	# Throwing on the run his chest turns to the target over his running legs (#704).
	if throw_on_run_legs_clip() != &"" and _aim_dir.length_squared() > 0.0001:
		torso_twist.look_toward(_aim_dir)
		torso_twist.set_weight(1.0)
		_pocket_twist_on = true
		return
	var want := controller.is_pocket_scrambling() and controller.is_pocket_locked() \
			and not _pre_snap and (throw_motion == null or not throw_motion.is_active()) \
			and controller.ball != null and is_instance_valid(controller.ball)
	if want:
		torso_twist.look_toward(Vector3(0.0, 0.0, float(controller.ball.attack_dir)))
		torso_twist.set_weight(1.0)
	elif _pocket_twist_on:
		torso_twist.release()
	_pocket_twist_on = want


## Is the pocket QB's chest twisted upfield (#704)? Public for tests.
func is_pocket_twist_on() -> bool:
	return _pocket_twist_on


## Plays the catch hands once per pass when it is about to arrive close to this body
## (UpperBodyLayer.catch_should_start). True when they started. Public for tests.
func try_start_catch_hands(time_left_s: float, landing_dist_m: float) -> bool:
	if _catch_hands_played or not UpperBodyLayer.catch_should_start(time_left_s, landing_dist_m, upper_body_tuning):
		return false
	var clip := _catch_clip(time_left_s)
	_catch_hands_played = play_upper_body(clip) or play_upper_body(upper_body_tuning.catch_clip)
	return _catch_hands_played


## The catch clip for the pass about to arrive (#755); the plain hands catch without one.
func _catch_clip(time_left_s: float) -> StringName:
	var ball: Ball = controller.incoming_ball if controller != null else null
	if ball == null or not is_instance_valid(ball) or not ball.is_inside_tree():
		return upper_body_tuning.catch_clip
	var arriving := ball.position_in(time_left_s) - ball.position_in(maxf(time_left_s - 0.05, 0.0))
	return BallPlayClips.catch_clip_for(upper_body_tuning.catch_clip,
			ball.global_position.y - controller.global_position.y, controller.velocity, arriving,
			controller.catch_stride_tuning, ball_play_tuning)


## Ball calls these (#755), as it does set_held_ball, so CPU bodies get them too.
func play_handoff_give(to: Node3D) -> void:
	if controller != null and to != null:
		_handoff_dir = (to.global_position - controller.global_position) * Vector3(1.0, 0.0, 1.0)
	play_upper_body(BallPlayClips.QB_HANDOFF)


func play_handoff_take() -> void:
	play_upper_body(BallPlayClips.RB_TAKE_HANDOFF)


func play_pump_fake(fake_s: float) -> void:
	play_upper_body(BallPlayClips.QB_PUMP_FAKE, fake_s)


## An incomplete pass to this man: he reacts if it came down at his hands.
func play_drop_react(ball_pos: Vector3, catch_radius_m: float) -> void:
	if controller != null and _catch_hands_played \
			and BallPlayClips.drop_reached(ball_pos, controller.global_position, catch_radius_m):
		play_upper_body(BallPlayClips.DROP_REACT)


## He has a loose ball: true when a recovery clip starts, so it is drawn on the turf till his hand is there.
func play_recovery() -> bool:
	if controller == null:
		return false
	var clip := BallPlayClips.recover_clip_for(controller.get_speed(), ball_play_tuning)
	if not _has_move_clip(clip):
		return false
	_fumble_age_s = INF
	ball_play.start_recovery(clip, _clip_length(clip), _clip_length(BallPlayClips.GET_UP_PRONE))
	return true


func is_ball_on_turf() -> bool:
	return ball_play.is_ball_on_turf()


func _ensure_tackle_wrap_clips() -> void:
	if animation_player == null:
		return
	var lib := animation_player.get_animation_library(&"")
	if lib == null:
		lib = AnimationLibrary.new()
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	elif not _owns_anim_library:
		lib = lib.duplicate() as AnimationLibrary
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	for pair: Array in [
			[TACKLE_WRAP_DEFENDER, TACKLE_WRAP_DEFENDER_SCENE],
			[TACKLE_WRAP_CARRIER, TACKLE_WRAP_CARRIER_SCENE]]:
		var clip_name := pair[0] as StringName
		if not lib.has_animation(clip_name):
			var anim := _load_wrap_clip(clip_name, pair[1] as PackedScene)
			if anim != null:
				lib.add_animation(clip_name, anim)


## Adds the stance clips to the player's library, their track paths renamed from the
## clip file's `Skeleton3D:<Bone>` to this model's own path (#525, #730). A model or
## file without one leaves that kind out of _stance_clips_ready.
func _ensure_stance_clips() -> void:
	_stance_clips_ready = {}
	if animation_player == null:
		return
	var lib := animation_player.get_animation_library(&"")
	if lib == null:
		lib = AnimationLibrary.new()
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	elif not _owns_anim_library:
		lib = lib.duplicate() as AnimationLibrary
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	for kind: StringName in STANCE_CLIPS:
		var clip_name: StringName = STANCE_CLIPS[kind].clip
		if not lib.has_animation(clip_name):
			var skeleton := find_child("Skeleton3D", true, false) as Skeleton3D
			var root := animation_player.get_node_or_null(animation_player.root_node)
			if skeleton == null or root == null:
				return
			var anim := _load_stance_clip(kind, String(root.get_path_to(skeleton)))
			if anim == null:
				continue
			lib.add_animation(clip_name, anim)
		_stance_clips_ready[kind] = true


## A kind's stance clip with its tracks pointed at `skeleton_path` (for example
## "Armature/Skeleton3D"), looping. Null when the clip file has no such clip.
static func _load_stance_clip(kind: StringName, skeleton_path: String) -> Animation:
	if not _stance_clip_cache.has(kind):
		var scene := (STANCE_CLIPS[kind].scene as PackedScene).instantiate()
		var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var source: StringName = STANCE_CLIPS[kind].source
		var cached: Animation = null
		if ap != null and ap.has_animation(source):
			cached = ap.get_animation(source).duplicate() as Animation
			cached.loop_mode = Animation.LOOP_LINEAR
		scene.free()
		if cached == null:
			return null
		_stance_clip_cache[kind] = cached
	var anim := (_stance_clip_cache[kind] as Animation).duplicate() as Animation
	for i in anim.get_track_count():
		var path := String(anim.track_get_path(i))
		if path.begins_with("Skeleton3D:"):
			anim.track_set_path(i, NodePath(skeleton_path + ":" + path.get_slice(":", 1)))
	return anim


static func _load_wrap_clip(clip_name: StringName, scene: PackedScene) -> Animation:
	if _wrap_clip_cache.has(clip_name):
		return _wrap_clip_cache[clip_name] as Animation
	if scene == null:
		return null
	var root := scene.instantiate()
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var anim: Animation = null
	if ap != null and ap.has_animation(clip_name):
		anim = ap.get_animation(clip_name).duplicate() as Animation
	root.free()
	if anim != null:
		_wrap_clip_cache[clip_name] = anim
	return anim


func _sync_tackle_clip() -> void:
	if animation_tree == null:
		return
	var wanted := tackle_motion.active_clip() if tackle_motion != null else &""
	if wanted == _tackle_clip:
		return
	_tackle_clip = wanted
	var target := String(wanted) if wanted != &"" else "locomotion"
	animation_tree.set(TACKLE_TRANSITION_PARAM, target)


## True when the player's dominant hand is LEFT (issue #632).
func is_left_handed_carrier() -> bool:
	return controller != null and controller.player_data != null \
			and controller.player_data.dominant_hand == PlayerData.Hand.LEFT


## Adds the batch-2 juke, spin and QB dropback clips to the player's library,
## retargeted from `Skeleton3D:<Bone>` to this model's skeleton (#578). When
## left-handed, carrier move clips are mirrored via ClipMirror (#632): juke_left
## mirrors juke_right (and vice versa) so footwork direction stays right while
## keeping the ball in the left hand. Missing clips stay unready.
func _ensure_move_clips(force_refresh := false) -> void:
	_move_clips_ready.clear()
	if animation_player == null:
		return
	var skel_path := _skeleton_path()
	if skel_path == "":
		return
	var lib := animation_player.get_animation_library(&"")
	if lib == null:
		lib = AnimationLibrary.new()
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	elif not _owns_anim_library:
		lib = lib.duplicate() as AnimationLibrary
		animation_player.remove_animation_library(&"")
		animation_player.add_animation_library(&"", lib)
		_owns_anim_library = true
	var mirror := is_left_handed_carrier() and bone_mirror_table != null
	_move_clips_mirrored = mirror
	for clip_name: StringName in _authored_clip_names():
		if not force_refresh and lib.has_animation(clip_name):
			_move_clips_ready[clip_name] = true
			continue
		var entry: Dictionary = _clip_entry(clip_name)
		var source_name := clip_name
		if mirror and entry.has("opposite"):
			source_name = entry["opposite"]
		# A side copy needs the bone table; without it the clip stays unready.
		if entry.get("side_mirror", false) and bone_mirror_table == null:
			continue
		var anim := _load_move_clip(source_name, skel_path)
		if anim != null and (entry.get("side_mirror", false)
				or (mirror and entry.get("ball_hand", false))):
			anim = ClipMirror.mirror_animation(anim, bone_mirror_table)
		if anim != null:
			if lib.has_animation(clip_name):
				lib.remove_animation(clip_name)
			lib.add_animation(clip_name, anim)
			_move_clips_ready[clip_name] = true


## Every authored clip's name: the `move` transition's, the `tackle` transition's,
## and the carrier locomotion blend space's.
static func _authored_clip_names() -> Array:
	return MOVE_CLIPS.keys() + TACKLE_CLIPS.keys() + CARRIER_LOCO_CLIPS.keys()


static func _clip_entry(clip_name: StringName) -> Dictionary:
	if MOVE_CLIPS.has(clip_name):
		return MOVE_CLIPS[clip_name]
	if TACKLE_CLIPS.has(clip_name):
		return TACKLE_CLIPS[clip_name]
	return CARRIER_LOCO_CLIPS.get(clip_name, {})


## The clip file of a table entry: its preloaded scene, or the scene at its "path" (null
## while that file is not in the project yet, #737).
static func _entry_scene(entry: Dictionary) -> PackedScene:
	if entry.has("scene"):
		return entry["scene"] as PackedScene
	var path := String(entry.get("path", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null


static func _load_move_clip(clip_name: StringName, skeleton_path: String) -> Animation:
	if not MOVE_CLIPS.has(clip_name) and not TACKLE_CLIPS.has(clip_name) \
			and not CARRIER_LOCO_CLIPS.has(clip_name):
		return null
	if not _move_clip_cache.has(clip_name):
		var entry: Dictionary = _clip_entry(clip_name)
		var scene := _entry_scene(entry)
		var source := entry["source"] as StringName
		var loop := entry["loop"] as bool
		var anim: Animation = null
		if scene != null:
			var root := scene.instantiate()
			var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null and ap.has_animation(source):
				anim = ap.get_animation(source).duplicate() as Animation
				anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
			root.free()
		_move_clip_cache[clip_name] = anim
	var cached := _move_clip_cache[clip_name] as Animation
	if cached == null:
		return null
	var out := cached.duplicate() as Animation
	for i in out.get_track_count():
		var path := String(out.track_get_path(i))
		if path.begins_with("Skeleton3D:"):
			out.track_set_path(i, NodePath(skeleton_path + ":" + path.get_slice(":", 1)))
	return out


## Name of the authored move or dropback clip currently driving the skeleton,
## or &"" when locomotion (or procedural fallback) is in control (#578).
func active_move_clip() -> StringName:
	return _move_clip


func _has_move_clip(clip_name: StringName) -> bool:
	return _move_clips_ready.get(clip_name, false) \
			and animation_player != null and animation_player.has_animation(clip_name)


func _is_carrier_move_clip_active() -> bool:
	return _move_clip == JUKE_LEFT or _move_clip == JUKE_RIGHT or _move_clip == SPIN_MOVE \
			or _move_clip == HURDLE or _move_clip == STYLE_HURDLE \
			or CarrierMoveClips.is_carrier_move_clip(_move_clip) \
			or BallPlayClips.is_recover_clip(_move_clip)


func _is_carrier_procedural_suppressed() -> bool:
	return _is_carrier_move_clip_active() or _suppress_carrier_procedural \
			or _hurdle_clip_wanted() != &""


## The hurdle clip CarrierMotion's hurdle is on and the model has (#517): hurdle.glb for the
## plain hurdle, style_hurdle.glb for the style hurdle (it turns backwards over the defender and
## round again). &"" with no hurdle on, or without the clip: the coded pose stays (the style
## hurdle stays procedural without its clip).
func _hurdle_clip_wanted() -> StringName:
	if carrier_motion == null:
		return &""
	var clip := &""
	match carrier_motion.motion:
		CarrierMotion.Motion.HURDLE:
			clip = HURDLE
		CarrierMotion.Motion.STYLE_HURDLE:
			clip = STYLE_HURDLE
	return clip if clip != &"" and _has_move_clip(clip) else &""


## The wall run or kick-off clip for the wall on this side (a wall on the body's left is
## the clip as authored), or &"" when the body is not on a wall or the model lacks it.
func _wall_clip() -> StringName:
	if controller == null or controller.wall_moves == null:
		return &""
	var base := &""
	var normal := Vector3.ZERO
	if controller.is_wall_running():
		base = WALL_RUN
		normal = controller.wall_moves.wall_normal
	elif spring_age_s < tuning.spring_s:
		base = WALL_KICK_OFF
		normal = _spring_wall_normal
	if base == &"":
		return &""
	# Facing +Z, +X is the body's left, so a wall on the left has its normal toward -X.
	var away := controller.global_basis.inverse() * normal
	var clip := base if away.x <= 0.0 else StringName(String(base) + "_right")
	return clip if _has_move_clip(clip) else &""


## The dive tackle's flight (looped) and its whiff landing, from the controller's lunge
## (#634), or &"" for any other tackle, or when the model lacks the clip.
func _dive_tackle_clip() -> StringName:
	# A dive that brought the carrier down lands chest-first on the turf and lies there.
	if tackle_motion != null and tackle_motion.dive_lands_on_clip() and _has_move_clip(TACKLE_WHIFF_LAND):
		return TACKLE_WHIFF_LAND
	if controller == null or controller.lunge_attempt() != Tackle.Attempt.DIVE:
		return &""
	# A hurdled diver is on the turf for the hurdle's knockdown: the dive clips would
	# stand him up and have him fall again (#737).
	if _watched_tackle != null and _watched_tackle.is_getting_up_from_hurdle(controller):
		return &""
	var clip := &""
	match controller.lunge_phase:
		PlayerController.LungePhase.ACTIVE:
			clip = TACKLE_DIVE_AIR
		PlayerController.LungePhase.RECOVER:
			clip = TACKLE_WHIFF_LAND
	return clip if clip != &"" and _has_move_clip(clip) else &""


## The knockdown fall or get-up clip while a blocker is down and the model has it.
## A hurdled diver falls forward, which the clip does not, so he stays procedural.
func _line_clip() -> StringName:
	if _knockdown_forward:
		# A hurdled tackler falls forward on his chest and gets up from prone (#737).
		var forward := &""
		if _down_age_s >= 0.0:
			forward = HURDLED_FALL
		elif _getup_age_s >= 0.0:
			forward = GET_UP_PRONE
		return forward if forward != &"" and _has_move_clip(forward) else &""
	var clip := &""
	if _down_age_s >= 0.0:
		clip = KNOCKDOWN_FALL
	elif _getup_age_s >= 0.0:
		clip = GET_UP
	elif _pancake_age_s < _clip_play_s(BLOCK_PANCAKE_FINISH) and _has_move_clip(BLOCK_PANCAKE_FINISH):
		return BLOCK_PANCAKE_FINISH
	else:
		return _lockup_clip()
	return clip if clip != &"" and _has_move_clip(clip) else &""


## The lockup clip for a body in a block (#231), blocker or held defender, while no
## shed move or knockdown is showing and the model has it; else the code lean.
func _lockup_clip() -> StringName:
	if _lockup_blend <= 0.0 or _shed_move >= 0 or _down_age_s >= 0.0 or _getup_age_s >= 0.0:
		return &""
	var clip := BLOCK_ENGAGE_BLOCKER if _lockup_is_blocker else BLOCK_ENGAGE_DEFENDER
	return clip if _has_move_clip(clip) else &""


## The carrier's dive (#737): carrier_dive plays from the lunge through the turf slide, then
## lies prone until get_up_prone plays after the whistle. &"" without the clip, or once he
## is up, so the coded dive_pose and slide stay as the fallback.
func _carrier_dive_clip() -> StringName:
	if controller == null or controller.carrier_moves == null:
		return &""
	var has_style := _has_move_clip(Style2Clips.STYLE_DIVE)
	var has_plain := _has_move_clip(CARRIER_DIVE)
	if controller.carrier_moves.state == CarrierMoves.State.DIVE:
		_dive_was_style = controller.carrier_moves.is_style_move
		return Style2Clips.dive_clip_for(_dive_was_style, has_style, has_plain)
	if _dive_down_age_s < 0.0:
		return &""
	var lying_s := _dive_lying_s()
	if _dive_down_age_s < lying_s:
		return Style2Clips.dive_clip_for(_dive_was_style, has_style, has_plain)
	if _has_move_clip(GET_UP_PRONE):
		return GET_UP_PRONE
	return &""


## Seconds after the landing that the dived carrier lies prone: the slide, then (when the
## model can get him up) the wait for the get-up. Without get_up_prone the dive ends with
## the slide, as before.
func _dive_lying_s() -> float:
	var lying_s := tuning.dive_slide_s
	if _has_move_clip(GET_UP_PRONE) and tackle_motion != null:
		lying_s += tackle_motion.tuning.carrier_getup_delay_s
	return lying_s


## Seconds after the landing until the dived carrier is back up.
func _dive_down_total_s() -> float:
	var total := _dive_lying_s()
	if _has_move_clip(GET_UP_PRONE) and tackle_motion != null:
		total += tackle_motion.tuning.carrier_getup_s
	return total


## The shed move's clip for this body (#737), the left or right copy by the side he goes,
## or &"" with no shed move on or no clip in the model.
func _shed_clip() -> StringName:
	if _shed_move < 0:
		return &""
	var clip := &""
	match _shed_move:
		Blocking.ShedMove.SWIM:
			clip = SHED_SWIM_LEFT if _shed_side >= 0.0 else SHED_SWIM
		Blocking.ShedMove.RIP:
			clip = SHED_RIP_LEFT if _shed_side >= 0.0 else SHED_RIP
		Blocking.ShedMove.POWER:
			clip = SHED_POWER
	return clip if clip != &"" and _has_move_clip(clip) else &""


func _wanted_move_clip() -> StringName:
	if controller == null:
		return &""
	if tackle_motion != null and tackle_motion.active_clip() != &"":
		return &""
	var grab_clip := _grab_clip()
	if grab_clip != &"":
		return grab_clip
	var press_clip := _press_clip()
	if press_clip != &"":
		return press_clip
	# The carrier of a big hit gets up from the ground (#634).
	if tackle_motion != null and tackle_motion.phase == TackleMotion.Phase.GETUP and _has_move_clip(GET_UP):
		return GET_UP
	# A hurdled tackler's fall and get-up outrank the dive clips (#737).
	if _knockdown_forward and (_down_age_s >= 0.0 or _getup_age_s >= 0.0):
		var hurdled_clip := _line_clip()
		if hurdled_clip != &"":
			return hurdled_clip
	# A defender knocked back by a toss or a broken tackle (#737).
	if _bhr_clip != &"" and _bhr_age_s < _bhr_play_s():
		return _bhr_clip
	var carrier_dive := _carrier_dive_clip()
	if carrier_dive != &"":
		return carrier_dive
	var dive_clip := _dive_tackle_clip()
	if dive_clip != &"":
		return dive_clip
	var standing_tackle := _standing_tackle_clip()
	if standing_tackle != &"":
		return standing_tackle
	var shed_clip := _shed_clip()
	if shed_clip != &"":
		return shed_clip
	# A fumble picked up or fallen on (#755).
	var recover_clip := ball_play.active_clip()
	if recover_clip != &"" and _has_move_clip(recover_clip):
		return recover_clip
	# The ball knocked loose by a hit or a strip (#745).
	if _fumble_age_s < _clip_play_s(FUMBLE_JARRED) and _has_move_clip(FUMBLE_JARRED):
		return FUMBLE_JARRED
	# A stumble the carrier keeps his feet through (#634).
	if _stumble_age_s < _clip_play_s(BROKEN_TACKLE_STUMBLE) and _has_move_clip(BROKEN_TACKLE_STUMBLE):
		return BROKEN_TACKLE_STUMBLE
	var trucked := carrier_move_clips.active_fall_clip(
			_has_move_clip(CarrierMoveClips.TRUCKED_FALL), _has_move_clip(GET_UP))
	if trucked != &"":
		return trucked
	var line_clip := _line_clip()
	if line_clip != &"":
		return line_clip
	if _center_snapping():
		return CENTER_SNAP
	var wall_clip := _wall_clip()
	if wall_clip != &"":
		return wall_clip
	if _react_clip != &"" and _react_age_s < wall_react.duration_s \
			and _has_move_clip(_react_clip):
		return _react_clip
	var hurdle_clip := _hurdle_clip_wanted()
	if hurdle_clip != &"":
		return hurdle_clip
	# The hurdle clip's landing plays out even after the jump window closes.
	if (_move_clip == HURDLE or _move_clip == STYLE_HURDLE) and _has_move_clip(_move_clip) \
			and _move_clip_age_s < _clip_play_s(_move_clip):
		return _move_clip
	if snap_air.air != &"" and _has_move_clip(snap_air.air):
		return snap_air.air
	var landing := _landing_clip()
	if landing != &"":
		return landing
	# A touchdown celebration drives the whole body while it plays (#738): the tackle,
	# dive, shed and line clips above still outrank it, and without the clip the coded
	# celebration pose stays on the body below.
	var celebration_clip := _celebration_clip(_celebrate_kind)
	if _celebrate_age_s >= 0.0 and celebration_clip != &"" and _has_move_clip(celebration_clip):
		return celebration_clip
	# A dead-ball phase drives the whole body at the whistle and the final
	# whistle (#758): the celebration and get-up blocks above still outrank it,
	# and Idle_A stays when no clip applies or the clip file is missing.
	var dead_ball := DeadBallClips.dead_ball_clip(_match_phase,
			DeadBallClips.is_tired(_fatigue_energy, fatigue), _my_score(), _other_score())
	if dead_ball != &"" and _has_move_clip(dead_ball):
		return dead_ball
	if controller.carrier_moves != null:
		match controller.carrier_moves.state:
			CarrierMoves.State.JUKE:
				var juke_clip := CarrierMoveClips.juke_clip_for(
						controller.carrier_moves.juke_variant, controller.carrier_moves.juke_side)
				if _has_move_clip(juke_clip):
					return juke_clip
				var fallback_juke := JUKE_LEFT if controller.carrier_moves.juke_side < 0 else JUKE_RIGHT
				return fallback_juke if _has_move_clip(fallback_juke) else &""
			CarrierMoves.State.TRUCK:
				return Style2Clips.truck_clip_for(controller.carrier_moves.is_style_move,
						_has_move_clip(Style2Clips.STYLE_TRUCK),
						_has_move_clip(CarrierMoveClips.TRUCK_SHOULDER))
			CarrierMoves.State.SPIN:
				return Style2Clips.spin_clip_for(controller.carrier_moves.is_style_move,
						_has_move_clip(Style2Clips.STYLE_SPIN), _has_move_clip(SPIN_MOVE))
			CarrierMoves.State.TAUNT:
				# The high step's looped clip drives the whole body while the pick is
				# the high step and the model has it (#738); without it the coded
				# high-step bob stays. The other two taunts play on the upper layer.
				if _taunt_kind == FlairPose.Taunt.HIGH_STEP and _has_move_clip(TAUNT_HIGH_STEP):
					return TAUNT_HIGH_STEP
	if THROW_MOVE_CLIPS.has(_throw_clip) and _throw_clip_running():
		return _throw_clip
	var run_legs := throw_on_run_legs_clip()
	if run_legs != &"":
		return run_legs
	if is_dropping_back() or is_pocket_backpedaling():
		return QB_DROPBACK if _has_move_clip(QB_DROPBACK) else &""
	var shuffle := pocket_shuffle_clip()
	if shuffle != &"" and _has_move_clip(shuffle):
		return shuffle
	if is_drop_setting():
		return QB_DROP_SET
	var pocket := pocket_clip()
	if pocket != &"" and _has_move_clip(pocket):
		return pocket
	if _timed_clip != &"" and _timed_clip_valid():
		return _timed_clip
	if carrier_run.turn_clip != &"" and _has_move_clip(carrier_run.turn_clip):
		return carrier_run.turn_clip
	var bite_clip := tackling_clips.active_bite_clip(_has_move_clip(TacklingClips.PUMP_FAKE_BITE))
	if bite_clip != &"":
		return bite_clip
	return _style_run_clip_wanted()


## Standing wrap or big-hit lunge and whiff-stumble clip (#754), or &"" if missing.
func _standing_tackle_clip() -> StringName:
	if controller == null:
		return &""
	var clip := TacklingClips.lunge_clip_for(controller.lunge_attempt(), controller.lunge_phase)
	return clip if clip != &"" and _has_move_clip(clip) else &""


func _has_carrier_loco_clips() -> bool:
	return _has_move_clip(CarrierRunClips.CARRIER_IDLE) \
			and _has_move_clip(CarrierRunClips.CARRIER_JOG) \
			and _has_move_clip(CarrierRunClips.CARRIER_SPRINT)


## Keeps a juke, spin, cut, run start or run stop clip on screen against new stick input
## (button mashing) until it has played its hold; anything else takes over at once.
func _held_move_clip(wanted: StringName) -> StringName:
	if _move_clip == CENTER_SNAP and snap_air.snap_age_s < SnapAirClips.CENTER_SNAP_RELEASE_S \
			and SNAP_HOLDS_OFF.has(wanted):
		return CENTER_SNAP
	if _move_clip == &"" or not HELD_CLIPS.has(_move_clip) or not SOFT_WANTS.has(wanted):
		return wanted
	if wanted == _move_clip and not _timed_restart:
		return wanted
	var play_s := _clip_play_s(_move_clip)
	var hold_s := play_s if _move_clip == JUKE_LEFT or _move_clip == JUKE_RIGHT else play_s * MIN_CLIP_SHARE
	if _move_clip_age_s < hold_s:
		_timed_restart = false
		return _move_clip
	return wanted


## The Ball tells the visual of whoever holds it (#734), so a CPU player, whose
## controller may have no ball set, still wraps his fingers round it.
func set_held_ball(ball: Ball) -> void:
	_held_ball = ball


func held_ball() -> Ball:
	return _held_ball if is_instance_valid(_held_ball) else null


## Fingers round the ball (#734), after every pose that moves the arms.
func _pose_ball_grip(skeleton: Skeleton3D) -> void:
	var ball := held_ball()
	if ball != null:
		ball.clear_arm_of_body(skeleton)  # palm on the body: swing the arm out (#741)
	var held: Variant = ball.grip_transform(skeleton) if ball != null else null
	_ball_grip.pose_bones(skeleton, held, ball.tuning if ball != null else null,
			animation_tree.get_process_delta_time() if animation_tree != null else 0.0)


## Starts the sharp cut, run start or run stop clip over the legs (#630): from the
## controller's plant, from a standstill into a run, and from a run into a stop.
## Every procedural pose they replace stays in code as the fallback.
func _step_locomotion_clips(delta: float) -> void:
	_timed_clip_age_s += delta
	if controller == null or controller.movement == null:
		return
	var movement := controller.movement
	var speed := controller.get_speed()
	var grounded := not controller.is_airborne()
	var planting := movement.is_planting() and grounded
	var released := movement.input_released
	if planting and not _was_planting:
		var cut := PLANT_CUT_LEFT if movement.plant_turn_sign() > 0.0 else PLANT_CUT_RIGHT
		if _has_move_clip(cut):
			_start_timed_clip(cut, 1.0)
	elif not planting and grounded and not released and _loco_prev_speed <= RUN_START_FROM_MPS \
			and speed > RUN_START_FROM_MPS and movement.target_speed_mps >= tuning.jog_speed_mps \
			and _has_move_clip(RUN_START):
		var start := _stance_start_clip()
		if start == &"":
			start = RUN_START
		else:
			# Its first frame is the stance's pose: cut to it, a blend would drag the feet.
			_stance_clip_on = false
			_stance_left_age_s = INF
			if animation_tree != null and _stance_node != null:
				_stance_node.xfade_time = 0.0
				animation_tree.set(STANCE_TRANSITION_PARAM, "none")
		_start_timed_clip(start, run_start_clip_scale(
				animation_player.get_animation(start).length, speed, movement))
	elif not planting and grounded and released and not _was_released \
			and speed >= tuning.jog_speed_mps and _has_move_clip(RUN_STOP):
		# Fit the clip to the time the controller takes to stop from this speed.
		var stop_s := speed / maxf(movement.tuning.deceleration(), 0.01) if movement.tuning != null else 0.0
		var length_s := animation_player.get_animation(RUN_STOP).length
		_start_timed_clip(RUN_STOP, clampf(length_s / stop_s, 0.8, RUN_STOP_MAX_SCALE) if stop_s > 0.0 else 1.0)
	_was_planting = planting
	_was_released = released
	_loco_prev_speed = speed


## Playback speed of the run start (#711): its length over the time this body takes to get
## from `speed` up to the speed it is steering toward, from 1x up to RUN_START_MAX_SCALE.
static func run_start_clip_scale(length_s: float, speed: float, movement: PlayerMovement) -> float:
	if movement == null or movement.tuning == null or length_s <= 0.0:
		return 1.0
	var rise_s := maxf(movement.target_speed_mps - speed, 0.0) / maxf(movement.tuning.acceleration(), 0.01)
	if rise_s <= 0.0:
		return RUN_START_MAX_SCALE
	return clampf(length_s / rise_s, 1.0, RUN_START_MAX_SCALE)


func _start_timed_clip(clip: StringName, scale: float) -> void:
	_timed_clip = clip
	_timed_clip_age_s = 0.0
	_timed_clip_scale = scale
	_timed_restart = true


## Whether the cut, run start or run stop clip still fits what the body is doing.
func _timed_clip_valid() -> bool:
	if controller == null or controller.movement == null or controller.is_airborne() \
			or _timed_clip_age_s >= _clip_play_s(_timed_clip):
		return false
	match _timed_clip:
		RUN_START, STANCE_START_THREE_POINT, STANCE_START_TWO_POINT:
			return not controller.movement.input_released and controller.get_speed() > RUN_START_FROM_MPS
		RUN_STOP:
			return controller.movement.input_released
	return true


func _sync_move_clip() -> void:
	if animation_tree == null:
		return
	if (is_left_handed_carrier() and bone_mirror_table != null) != _move_clips_mirrored:
		_ensure_move_clips(true)
	var wanted := _held_move_clip(_wanted_move_clip())
	if wanted == QB_DROPBACK and controller != null:
		var drop_scale := dropback_clip_scale(controller.get_speed(), drop)
		animation_tree.set(DROPBACK_SCALE_PARAM, drop_scale)
	elif (wanted == QB_POCKET_SHUFFLE_RIGHT or wanted == QB_POCKET_SHUFFLE_LEFT) and controller != null:
		animation_tree.set(_scale_param(wanted), shuffle_clip_scale(controller.get_speed(), drop))
	elif wanted == QB_SCRAMBLE_RUN and controller != null:
		animation_tree.set(_scale_param(wanted), scramble_clip_scale(controller.get_speed(), drop))
	elif wanted == QB_POCKET_MOVE and controller != null:
		animation_tree.set(_scale_param(wanted), pocket_move_clip_scale(controller.get_speed(), drop))
	elif wanted == QB_POCKET_SET:
		animation_tree.set(_scale_param(wanted), 1.0)
	elif wanted != &"":
		animation_tree.set(_scale_param(wanted), _clip_scale(wanted))
	var react_restart := _bhr_restart and wanted == _bhr_clip and wanted != &""
	_bhr_restart = false
	var bounce_restart := _react_restart and wanted == _react_clip and wanted != &""
	_react_restart = false
	if wanted != _move_clip or react_restart or bounce_restart \
			or (_timed_restart and wanted == _timed_clip and wanted != &""):
		if wanted == BIG_HIT_REACT_CLIP or wanted == HURDLED_FALL or DEAD_BALL_CLIPS.has(wanted):
			animation_tree.set("parameters/%s_seek/seek_request" % wanted, _entry_s(wanted))
		var leaving := _move_clip
		_move_clip = wanted
		_move_clip_age_s = 0.0
		var target := String(wanted) if wanted != &"" else "locomotion"
		if _move_node != null:
			var cut := wanted == STANCE_START_THREE_POINT or wanted == STANCE_START_TWO_POINT \
					or wanted == CENTER_SNAP
			# A style run blends in and out over the coded pose's blend time (#745).
			var xfade := flair.style_run_blend_s if STYLE_RUN_CLIPS.has(wanted) \
					or STYLE_RUN_CLIPS.has(leaving) else MOVE_XFADE_S
			# The through-the-legs throw ends turned away from the aim: turn back slower.
			if leaving == QB_THROW_THROUGH_LEGS:
				xfade = tuning.trick_turn_back_s
			_move_node.xfade_time = 0.0 if cut else xfade
		animation_tree.set(MOVE_TRANSITION_PARAM, target)
	_timed_restart = false
	if _is_carrier_move_clip_active():
		_suppress_carrier_procedural = true
	elif _suppress_carrier_procedural:
		var unclipped_move := controller != null and controller.carrier_moves != null \
				and (controller.carrier_moves.state == CarrierMoves.State.JUKE \
				or controller.carrier_moves.state == CarrierMoves.State.SPIN)
		if unclipped_move or carrier_motion == null or not carrier_motion.is_active():
			_suppress_carrier_procedural = false
		elif carrier_motion.motion in [
				CarrierMotion.Motion.HURDLE,
				CarrierMotion.Motion.STYLE_HURDLE,
				CarrierMotion.Motion.STIFF_ARM,
				CarrierMotion.Motion.STYLE_STIFF_ARM]:
			_suppress_carrier_procedural = false


## Playback speed of the dropback clip at a ground speed (#578, #654, #704): the
## steps keep pace with the body between backpedal_min_scale and backpedal_max_scale.
static func dropback_clip_scale(speed_mps: float, d: QBDropTuning) -> float:
	return clampf(speed_mps / d.backpedal_clip_base_mps, d.backpedal_min_scale, d.backpedal_max_scale)


## Clips with a seek node in front of them: the throws are scrubbed to the windup (#704),
## the big-hit reaction and the hurdled fall start part-way in (#737), and the air clips
## are fitted to the time left in the air (#739).
static func _has_seek(clip_name: StringName) -> bool:
	return THROW_CLIP_RELEASE_S.has(clip_name) or clip_name == BIG_HIT_REACT_CLIP \
			or clip_name == HURDLED_FALL or clip_name == JUMP_AIR or clip_name == SWAT_LEAP \
			or DEAD_BALL_CLIPS.has(clip_name)


## Where a clip that starts part-way in begins, in clip seconds (#737): a bounce starts
## at the landing; a diver's hurdled fall starts where tackle_dive_air's pose is.
func _entry_s(clip_name: StringName) -> float:
	if clip_name == BIG_HIT_REACT_CLIP:
		return _bhr_from_s
	if clip_name == HURDLED_FALL and _hurdled_diver:
		return tuning.hurdled_fall_diver_entry_s
	# A dead-ball loop starts at this body's own offset, so a team at the
	# whistle never moves in sync (#758).
	if DEAD_BALL_CLIPS.has(clip_name):
		return _dead_ball_entry_s
	return 0.0


## The tree parameter that sets a move clip's playback speed.
static func _scale_param(clip_name: StringName) -> String:
	return "parameters/%s_scale/scale" % clip_name


## Playback speed of a move clip: the juke and spin run fast, the hurdle (and the style
## hurdle, with the same key frames, #745) lands as the
## jump does, the kick-off and get-up fit the controller's own times (#517).
func _clip_scale(clip_name: StringName) -> float:
	var length_s := 0.0
	if animation_player != null and animation_player.has_animation(clip_name):
		length_s = animation_player.get_animation(clip_name).length
	match clip_name:
		JUKE_LEFT, JUKE_RIGHT:
			return JUKE_CLIP_SCALE
		SPIN_MOVE:
			return SPIN_CLIP_SCALE
		HURDLE, STYLE_HURDLE:
			# The clip's feet touch down on frame 11 (26 for the style hurdle, see
			# moves_batch1.md): put that on the controller's touchdown, so the jump's
			# height stays the game's.
			var air_s := controller.wall_moves.hurdle_airtime() \
					if controller != null and controller.wall_moves != null else 0.0
			var down_s := STYLE_HURDLE_TOUCHDOWN_S if clip_name == STYLE_HURDLE else HURDLE_TOUCHDOWN_S
			return clampf(down_s / air_s, 0.5, 3.0) if air_s > 0.0 else 1.0
		LAND_RUN:
			return snap_air.land_speed
		WALL_KICK_OFF, WALL_KICK_OFF_RIGHT:
			return clampf(length_s / maxf(tuning.spring_s, 0.01), 0.5, 3.0) if length_s > 0.0 else 1.0
		WALL_BOUNCE_REACT, WALL_BOUNCE_REACT_RIGHT, FENCE_BOUNCE_REACT, FENCE_BOUNCE_REACT_RIGHT:
			return _fit_scale(length_s, wall_react.duration_s)
		PLANT_CUT_LEFT, PLANT_CUT_RIGHT, RUN_START, RUN_STOP, STANCE_START_THREE_POINT, STANCE_START_TWO_POINT:
			return _timed_clip_scale if clip_name == _timed_clip else 1.0
		TACKLE_WHIFF_LAND:
			# A dive that connected plays the landing at its own speed and stops where
			# the slide does, lying on the turf.
			if tackle_motion != null and tackle_motion.dive_lands_on_clip():
				return 1.0 if _move_clip_age_s < DIVE_LAND_HOLD_S else 0.0
			# Lands as the lunge's whiff recovery ends.
			var recover_s := _tackle_tuning_value(&"lunge_whiff_recover_s")
			return clampf(length_s / recover_s, 0.5, 3.0) if length_s > 0.0 and recover_s > 0.0 else 1.0
		BROKEN_TACKLE_STUMBLE:
			var stumble_s := _tackle_tuning_value(&"stumble_recover_s")
			return clampf(length_s / stumble_s, 0.5, 3.0) if length_s > 0.0 and stumble_s > 0.0 else 1.0
		CARRIER_DIVE, Style2Clips.STYLE_DIVE:
			# Key times are authored for the dive and the slide together (#737).
			var dive_s := controller.carrier_moves.tuning.dive_duration_s \
					if controller != null and controller.carrier_moves != null \
					and controller.carrier_moves.tuning != null else 0.0
			var total_s := dive_s + tuning.dive_slide_s
			return clampf(length_s / total_s, 0.5, 3.0) if length_s > 0.0 and total_s > 0.0 else 1.0
		Style2Clips.STYLE_SPIN:
			var spin_s := controller.carrier_moves.tuning.spin_duration_s \
					if controller != null and controller.carrier_moves != null \
					and controller.carrier_moves.tuning != null else 0.0
			return _fit_scale(length_s, spin_s)
		SHED_SWIM, SHED_SWIM_LEFT:
			return _fit_scale(length_s, tuning.swim_s)
		SHED_RIP, SHED_RIP_LEFT:
			return _fit_scale(length_s, tuning.rip_s)
		SHED_POWER:
			return _fit_scale(length_s, tuning.power_s)
		GET_UP_PRONE:
			var getup_s := tuning.knockdown_getup_s
			if _dive_down_age_s >= 0.0 and tackle_motion != null:
				getup_s = tackle_motion.tuning.carrier_getup_s
			else:
				var hurdle_getup_s := _tackle_tuning_value(&"hurdle_getup_s")
				if hurdle_getup_s > 0.0:
					getup_s = hurdle_getup_s
			return _fit_scale(length_s, getup_s)
		STYLE_RUN_THROUGH_LEGS, STYLE_RUN_BACKWARDS, STYLE_RUN_DANCE:
			return style_run_clip_scale(length_s, time_scale, tuning.stride_hz)
		KNOCKDOWN_FALL:
			return KNOCKDOWN_FALL_CLIP_SCALE
		TAUNT_HIGH_STEP:
			# The high step keeps pace with the taunting carrier (#738). Guarded like
			# the tree's other cases: the scale params are built in _ready, before
			# the controller's movement node exists.
			var speed := 0.0
			var mt: MovementTuning = null
			if controller != null and controller.movement != null:
				speed = controller.get_speed()
				mt = controller.movement.tuning
			return high_step_clip_scale(speed, mt,
					controller.carrier_tuning if controller != null else null, tuning)
		GET_UP:
			return clampf(length_s / maxf(tuning.knockdown_getup_s, 0.01), 0.5, 3.0) if length_s > 0.0 else 1.0
		CarrierRunClips.TURN_IN_PLACE_LEFT_90, CarrierRunClips.TURN_IN_PLACE_RIGHT_90:
			return carrier_run.turn_scale
		CarrierMoveClips.TRUCK_SHOULDER, Style2Clips.STYLE_TRUCK:
			var truck_s := controller.carrier_moves.tuning.truck_duration_s \
					if controller != null and controller.carrier_moves != null \
					and controller.carrier_moves.tuning != null else 0.0
			return _fit_scale(length_s, truck_s)
		Style2Clips.CELEBRATE_SHIMMY, Style2Clips.CELEBRATE_BOW, Style2Clips.CELEBRATE_DOUBLE_FLEX, \
		Style2Clips.CELEBRATE_KNEE_SLIDE, Style2Clips.CELEBRATE_POINT_SKY, \
		Style2Clips.CELEBRATE_SACK, Style2Clips.CELEBRATE_PICK, \
		Style2Clips.CELEBRATE_BIG_HIT, Style2Clips.CELEBRATE_FORCED_FUMBLE:
			return _fit_scale(length_s, flair.celebration_s if flair != null else 0.0)
		CarrierMoveClips.JUKE_HOP_LEFT, CarrierMoveClips.JUKE_HOP_RIGHT:
			var hop_s := carrier_motion.tuning.juke_hop_s \
					if carrier_motion != null and carrier_motion.tuning != null else 0.0
			return _fit_scale(length_s, hop_s)
		CarrierMoveClips.HEAD_FAKE_LEFT, CarrierMoveClips.HEAD_FAKE_RIGHT:
			var fake_s := carrier_motion.tuning.head_fake_s \
					if carrier_motion != null and carrier_motion.tuning != null else 0.0
			return _fit_scale(length_s, fake_s)
		TacklingClips.TACKLE_LUNGE_WRAP, TacklingClips.TACKLE_LUNGE_BIG_HIT:
			return _fit_scale(length_s, tuning.tackle_lunge_s)
		TacklingClips.PUMP_FAKE_BITE:
			return _fit_scale(length_s, tackling_clips.bite_duration_s)
	return 1.0


## Playback speed that fits a clip of `length_s` into `play_s`, kept between half and triple speed.
static func _fit_scale(length_s: float, play_s: float) -> float:
	return clampf(length_s / play_s, 0.5, 3.0) if length_s > 0.0 and play_s > 0.0 else 1.0


## One number from the match's tackle tuning, or 0 when there is no Tackle node yet.
func _tackle_tuning_value(key: StringName) -> float:
	if controller == null or controller.tackle == null or controller.tackle.tuning == null:
		return 0.0
	return float(controller.tackle.tuning.get(key))


## Seconds a one-shot clip takes on screen at its playback speed.
func _clip_play_s(clip_name: StringName) -> float:
	if animation_player == null or not animation_player.has_animation(clip_name):
		return 0.0
	return animation_player.get_animation(clip_name).length / maxf(_clip_scale(clip_name), 0.01)


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node
