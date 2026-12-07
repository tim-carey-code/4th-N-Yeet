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

# --- Saves (emitted by SaveService) ---

## SaveService.save_slot() wrote the slot to disk.
signal save_completed(slot: int)

## SaveService.save_slot() could not write the slot; error is a Godot Error.
signal save_failed(slot: int, error: int)

# --- Audio (emitted by AudioService) ---

## An announcer line started playing. line_id is the id given to
## AudioService.queue_announcer_line() (empty if none).
signal announcer_line_started(line_id: StringName)

## An announcer line ended or was skipped. Fires before the next queued line
## starts, and once more lines are done the music is coming back up.
signal announcer_line_finished(line_id: StringName)
