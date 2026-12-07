extends Node
## Global signal bus (autoload "Events").
##
## Systems emit and listen here instead of calling each other
## (docs/gdd/14-godot-technical-architecture.md). Add a signal only when a
## system needs it, with a comment saying who emits it. Match flow signals
## belong to the match state machine and are added with it.

## GameSettings: a setting's value changed (by the player, a reset or a load).
signal setting_changed(section: StringName, key: StringName, value: Variant)

## GameSettings: settings were loaded from disk or reset, so read them all again.
signal settings_reloaded
