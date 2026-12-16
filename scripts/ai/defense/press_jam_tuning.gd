# Press jam tuning: a man defender lined up on his receiver at the snap can jam
# him at the line. Every number here is a GUESS for the game designer; the data
# file is data/rules/press_jam_tuning.tres.
class_name PressJamTuning
extends Resource

## Master switch. Off: no CPU defender ever presses.
@export var enabled := true
## Chance an eligible CPU man defender presses (0 to 1).
@export_range(0.0, 1.0) var press_chance := 0.5
## A man defender up to this far (metres) off the line, on his receiver's goal-line
## side, may step up to press before the snap.
@export var align_range_m := 7.0
## Where he stands: this far (metres) in front of the receiver, shaded this far toward
## the middle of the field.
@export var press_gap_m := 1.0
@export var inside_shade_m := 0.3
## Defender and receiver bodies this close (metres) at the snap are in press range.
@export var press_range_m := 2.4
## The defender must stand at least this far (metres) on the goal-line side of his
## receiver (a negative number lets him be slightly beside him).
@export var min_front_m := -0.2
## Seconds an even jam holds the receiver, then the +/- per rating point swing.
@export var base_hold_s := 0.55
@export var hold_s_per_rating_point := 0.012
@export var min_hold_s := 0.3
@export var max_hold_s := 0.95
## Receiver speed cap (share of top speed) while jammed, and the defender's.
@export_range(0.0, 1.0) var receiver_speed_scale := 0.2
## Metres the receiver is shoved sideways, toward the sideline side he stands on.
@export var shove_m := 0.7
## Fresh presses of a juke, spin or stiff arm that break a human receiver free.
@export var escape_presses := 2
## A CPU receiver breaks the jam at this chance per jam, scaled by elusiveness / 60.
@export_range(0.0, 1.0) var cpu_escape_chance := 0.25
## A receiver who breaks the jam shoves the defender off: the defender then stands
## still this long (seconds) while the receiver runs free.
@export var beaten_defender_stall_s := 0.5
## The receiver may not be jammed again this long (seconds) after a jam.
@export var jam_cooldown_s := 99.0
## Jams only happen in the first seconds of the play (at the snap).
@export var snap_window_s := 0.25


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if press_range_m <= 0.0:
		errors.append("press range must be positive")
	if min_hold_s <= 0.0 or max_hold_s < min_hold_s:
		errors.append("hold times must be positive and max at least min")
	if receiver_speed_scale < 0.0 or receiver_speed_scale > 1.0:
		errors.append("receiver speed scale must be 0 to 1")
	return errors
