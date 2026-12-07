class_name SettingsDefaults
extends Resource
## Default value for every option GameSettings knows about.
##
## Keys are sections, values are dictionaries of setting key to default value,
## e.g. { "audio": { "master_volume": 1.0 } }. The type of each default is the
## type GameSettings accepts for that setting.

@export var values: Dictionary = {}
