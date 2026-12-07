class_name SaveConfig
extends Resource
## Numbers SaveService needs, kept in data/ (ADR 0009).

## Franchise save slots the player can use
## (docs/gdd/09-franchise-mode-seasons-draft-and-progression.md). The value
## lives in data/settings/save_config.tres; 0 here means "not set".
@export_range(0, 99) var slot_count: int = 0
