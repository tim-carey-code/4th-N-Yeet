# What the defense needs to know about the offense each step (issues #25, #91):
# where its players are and how fast they move, who can catch or carry, who has
# the ball and where a pass will come down. DefenseCoordinator reads only this,
# so the same brains run against the headless OffenseCoordinator (from_coordinator)
# and against live bodies in a match, human or AI (AIDefenseDriver fills it).
class_name OffenseView
extends RefCounted

## Field yards and yards/sec by role.
var positions: Dictionary[StringName, Vector2] = {}
var velocities: Dictionary[StringName, Vector2] = {}
## Roles that run routes or carry (man coverage targets).
var eligible_roles: Array[StringName] = []
var qb_role: StringName = &""
## Who has the ball (empty while it's in the air, loose or dead).
var carrier_role: StringName = &""
## True when the QB has left the pocket with the ball.
var qb_scrambling: bool = false
## The carrier's state (#464): Turbo 0 to 1, taunting, or in a style move or run.
## The headless offense has none of these, so they stay at their defaults there.
var carrier_turbo: float = 1.0
var carrier_taunting: bool = false
var carrier_styling: bool = false
## True while the carrier's juke or spin can make a tackler whiff (its move or
## its evade window). Defender IQ: a defender who reads it waits it out.
var carrier_shaking: bool = false
var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
var ball_target_role: StringName = &""


## Fills the view from the headless offense (in place, so a step allocates nothing).
func fill_from_coordinator(offense: OffenseCoordinator) -> OffenseView:
	positions.clear()
	velocities.clear()
	eligible_roles.clear()
	for role: StringName in offense.brains:
		var brain := offense.brains[role]
		positions[role] = brain.position_yd
		velocities[role] = brain.velocity_yd
		if brain is ReceiverAI or brain is CarrierAI:
			eligible_roles.append(role)
	qb_role = offense.qb.role if offense.qb != null else &""
	carrier_role = offense.ball_carrier_role
	qb_scrambling = offense.status == OffenseCoordinator.PlayStatus.QB_SCRAMBLING
	ball_in_flight = offense.ball_in_flight
	ball_landing_yd = offense.ball_landing_yd
	ball_target_role = offense.ball_target_role
	return self


static func from_coordinator(offense: OffenseCoordinator) -> OffenseView:
	return OffenseView.new().fill_from_coordinator(offense)


## The roles of a play that route or carry, and its QB, as the offense
## coordinator would sort them (ROUTE and CARRY are eligible).
func set_roles_from_play(offense_play: Play) -> void:
	eligible_roles.clear()
	qb_role = &""
	if offense_play == null:
		return
	for slot: FormationSlot in offense_play.formation.slots:
		var a := offense_play.assignment_for(slot.role)
		if a == null:
			continue
		match a.kind:
			PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.CARRY:
				eligible_roles.append(slot.role)
			PlayAssignment.Kind.QB_DROP:
				qb_role = slot.role
