class_name SteamConfig
extends Resource
## Settings for SteamService, kept in data/steam/steam_config.tres.
## No app id here: the id and steam_appid.txt are Steam settings that a CEO
## sets up with the GodotSteam step. Until then GodotSteam reads Steam's own.

## Name GodotSteam registers its singleton under.
@export var singleton_name: StringName = &"Steam"
## Seconds between checks for a Steam client that started after the game, while
## the addon is present but not connected yet. 0 turns the retry off.
@export var reconnect_seconds: float = 0.0
## Text box shape for the on-screen keyboard (Steam's EGamepadTextInputLineMode:
## 0 is one line, 1 is several lines).
@export var keyboard_line_mode: int = 0
## Steam's EGamepadTextInputMode: 0 is normal text, 1 is a password.
@export var keyboard_input_mode: int = 0
## Longest text the on-screen keyboard accepts.
@export var keyboard_max_characters: int = 32
