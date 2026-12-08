class_name AnnouncerCatalog
extends Resource
## The announcer lines MatchAnnouncer can queue
## (data/audio/announcer_catalog.tres).

@export var lines: Array[AnnouncerLine] = []


## The line with this id, or null.
func find_line(line_id: StringName) -> AnnouncerLine:
	for line in lines:
		if line != null and line.id == line_id:
			return line
	return null


## Problems with the catalog (empty means fine): missing stream, duplicate id.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var seen := {}
	for line in lines:
		if line == null:
			problems.append("empty line slot")
			continue
		if line.id == &"":
			problems.append("line without id")
		elif seen.has(line.id):
			problems.append("duplicate line %s" % line.id)
		seen[line.id] = true
		if line.stream == null:
			problems.append("line %s has no stream" % line.id)
	return problems
