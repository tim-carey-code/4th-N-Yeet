# Audits a playbook (Array of Play resources) against a TeamConfig and ArenaData
# for legality, unique names, category diversity, and sideline wall bounds
# (issue #362). Pure RefCounted, read-only.
class_name PlaybookAuditor
extends RefCounted


static func audit(playbook: Array[Play], team_config: TeamConfig, arena: ArenaData,
		side: Formation.Side) -> PackedStringArray:
	var errors := PackedStringArray()
	if playbook.is_empty():
		errors.append("playbook cannot be empty")
		return errors
	var seen_names := {}
	var wall_limit_x: float = (arena.field_width_yd * 0.5 + arena.apron_yd) if arena != null else INF
	var player_count: int = team_config.players_on_field if team_config != null else 0
	for i in playbook.size():
		var play := playbook[i]
		if play == null:
			errors.append("play %d is null" % i)
			continue
		for e in play.validate(player_count):
			errors.append(e)
		if play.formation != null and play.formation.side != side:
			errors.append("play '%s' has wrong formation side" % play.display_name)
		if seen_names.has(play.display_name):
			errors.append("duplicate play name '%s'" % play.display_name)
		seen_names[play.display_name] = true
		if arena != null and play.formation != null:
			for slot: FormationSlot in play.formation.slots:
				if slot != null and absf(slot.offset_yd.x) > wall_limit_x:
					errors.append("play '%s' slot %s exceeds arena width" % [play.display_name, slot.role])
			# A waypoint's x counts inward from the slot, so use the play's own
			# conversion instead of adding it to the slot's x (#373).
			for a: PlayAssignment in play.assignments:
				if a == null:
					continue
				for point: Vector2 in play.waypoints_in_formation_space(a.role):
					if absf(point.x) > wall_limit_x:
						errors.append("play '%s' waypoint for %s exceeds arena width (%.1f > %.1f)" % [
							play.display_name, a.role, absf(point.x), wall_limit_x])
	return errors


static func category_counts(playbook: Array[Play]) -> Dictionary:
	var counts := {}
	for play: Play in playbook:
		if play == null:
			continue
		counts[play.category] = int(counts.get(play.category, 0)) + 1
	return counts
