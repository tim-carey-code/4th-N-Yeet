class_name SettingsDefaults
extends Resource
## Default value, and allowed values, for every option GameSettings knows about.
##
## values: section -> { key -> default }, e.g. { &"audio": { &"master_volume": 1.0 } }.
## The type of each default is the type GameSettings accepts for that setting.
##
## limits: optional, section -> { key -> rule }. A rule is either
##   { "min": <number>, "max": <number> } for numbers (inclusive), or
##   { "options": [<allowed values>] } for a fixed list (difficulty, frame cap...).
## A setting with no rule accepts any value of the right type. Floats must
## always be finite.

@export var values: Dictionary[StringName, Dictionary] = {}
@export var limits: Dictionary[StringName, Dictionary] = {}
