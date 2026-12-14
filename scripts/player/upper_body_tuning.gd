# Upper-body animation layer (issue #549): when the authored upper-body clips play
# and how they blend. Every value is a Guess, tuned by eye in a live match in
# data/players/upper_body_tuning.tres; script defaults are zero or empty.
class_name UpperBodyTuning
extends Resource

## The bone whose subtree the layer owns. The clip drives this bone and every
## bone below it (spine, arms, hands, head); the legs and hips keep the run clips.
@export var root_bone: StringName = &""
## Seconds the layer fades in over, and out over when the clip ends.
@export var fade_in_s: float = 0.0
@export var fade_out_s: float = 0.0
## The fade-in of a "quick_fade" clip (the strip's chop, #737), whose contact frame
## would otherwise land inside fade_in_s.
@export var quick_fade_in_s: float = 0.0

@export_group("Catch hands")
## The layer clip a catch attempt plays (a key of UpperBodyLayer.CLIPS).
@export var catch_clip: StringName = &""
## Seconds into the clip where the hands meet the ball. The clip starts this long
## before the ball arrives so the hands are ready when it gets there.
@export var catch_contact_s: float = 0.0
## A pass only draws the hands when it lands within this many meters of the body.
@export var catch_trigger_radius_m: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if root_bone == &"":
		errors.append("root_bone is empty")
	if fade_in_s < 0.0 or fade_out_s < 0.0 or quick_fade_in_s < 0.0:
		errors.append("fades must not be negative")
	if catch_clip == &"":
		errors.append("catch_clip is empty")
	elif not UpperBodyLayer.CLIPS.has(catch_clip):
		errors.append("catch_clip %s is not a layer clip" % catch_clip)
	if catch_contact_s < 0.0:
		errors.append("catch_contact_s must not be negative")
	if catch_trigger_radius_m <= 0.0:
		errors.append("catch_trigger_radius_m must be above 0")
	return errors
