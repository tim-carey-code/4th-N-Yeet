extends Node
## Global signal bus (autoload "Events").
##
## Systems emit and listen here instead of calling each other
## (docs/gdd/14-godot-technical-architecture.md). Rules for this file:
## - Signals are grouped under a header per emitter.
## - A signal is added in the PR that first emits it, with a comment saying
##   exactly when it fires. Match flow signals come with the match state machine.

# --- Settings (emitted by GameSettings) ---

## One setting changed through GameSettings.set_value(), including each key
## that reset_section() or reset_all() puts back to its default. Not emitted
## by load_settings(); listen to settings_reloaded for that.
signal setting_changed(section: StringName, key: StringName, value: Variant)

## load_settings() finished (at startup, or when called again). Every value
## may have changed, so read the ones you use again.
signal settings_reloaded
