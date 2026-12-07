class_name AudioTuning
extends Resource
## Feel numbers for AudioService, kept in data/audio/audio_tuning.tres.

## How far the Music bus drops while an announcer line plays, in decibels
## (a negative number). Placeholder until the Audio Designer mixes it.
@export var duck_db: float = -12.0
## Seconds for the music to reach the ducked level when a line starts.
@export var duck_fade_in: float = 0.15
## Seconds for the music to come back after the last queued line ends.
@export var duck_fade_out: float = 0.5
## Most lines waiting in the announcer queue; a new line over this is dropped.
@export var max_queued_lines: int = 8
