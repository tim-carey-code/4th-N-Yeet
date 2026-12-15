# Motion and sound for the Molten Steel UI (issue #794, art bible section 6:
# sparks fly off the focused item, plates slam in with a small shake, metal
# clank on focus, slam and hiss on confirm). Values live in data/ui/ui_fx_tuning.tres.
class_name UiFxTuning
extends Resource

@export_group("Sound")
## Catalog cues (data/audio/sfx_catalog.tres) for focus moves and presses.
@export var focus_cue: StringName = &"ui_focus"
@export var confirm_cue: StringName = &"ui_confirm"
## Focus sound on every focus move, project-wide.
@export var focus_sound: bool = true

@export_group("Sparks")
## Sparks fly off the item that just took focus.
@export var sparks: bool = true
@export_range(1, 64) var spark_count: int = 24
## Seconds each spark lives.
@export var spark_lifetime_sec: float = 0.42
@export var spark_speed_min: float = 90.0
@export var spark_speed_max: float = 260.0
## Downward pull on the sparks, pixels per second squared.
@export var spark_gravity: float = 900.0
@export var spark_size_px: float = 4.0
## Spark colour from birth to death.
@export var spark_hot_color: Color = Color("#FFE6A8")
@export var spark_mid_color: Color = Color("#FF9A3C")
@export var spark_cold_color: Color = Color(0.91, 0.35, 0.05, 0.0)
## Emitters kept ready, so quick focus moves never wait.
@export_range(1, 8) var spark_pool: int = 3

@export_group("Press punch")
## A pressed button squashes to this scale and springs back.
@export var press_scale: float = 0.93
@export var press_sec: float = 0.12

@export_group("Slam in")
## Screens and plates slam in from this scale, then shake.
@export var slam_from_scale: float = 1.14
@export var slam_sec: float = 0.16
## Shake after the slam, in degrees and seconds. Off when Screen shake is off.
@export var slam_shake_deg: float = 1.2
@export var slam_shake_sec: float = 0.14
