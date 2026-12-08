class_name AnnouncerLine
extends Resource
## One announcer callout: its file and how badly it wants to play
## (data/audio/announcer_catalog.tres).

## The name code uses to ask for it, e.g. &"touchdown".
@export var id: StringName = &""
@export var stream: AudioStream
## Who wins when the queue is full: 0 waits like everyone else (and is dropped
## when there is no room), 1 or more pushes through by clearing the waiting
## lines. The line that is playing is never cut.
@export_range(0, 2) var priority: int = 0
