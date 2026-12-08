class_name SfxCue
extends Resource
## One sound effect: which file, which bus, how loud (data/audio/sfx_catalog.tres).

## The name code uses to play it, e.g. &"whistle".
@export var id: StringName = &""
@export var stream: AudioStream
## Bus it plays on: "SFX", "Crowd" or "UI" (AudioService.BUS_SETTINGS).
@export var bus: StringName = &"SFX"
## Level of this cue before the bus slider, in dB (0 = as exported).
@export_range(-40.0, 6.0) var volume_db: float = 0.0
## Random pitch spread (+/- fraction) so repeats do not sound identical.
@export_range(0.0, 0.3) var pitch_jitter: float = 0.0
## Plays until stopped (beds), via AudioService.start_loop().
@export var loop: bool = false
