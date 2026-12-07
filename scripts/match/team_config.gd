# Team size for a game format (7v7 now, 11v11 later), from
# docs/gdd/03-rules-of-the-game.md and docs/decisions/0008-7v7-with-11v11-option.md.
# No code may assume 7: read it from here.
class_name TeamConfig
extends Resource

## Players each team has on the field.
@export var players_on_field: int = 0
## Bench players per team.
@export var bench_size: int = 0


func roster_size() -> int:
	return players_on_field + bench_size
