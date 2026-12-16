class_name MusicTrack
extends Resource
## One song of the match soundtrack (a row of data/audio/match_playlist.tres).

## Shown in the "Now playing" toast.
@export var title := ""
## The song. Import it with loop off (the playlist moves on at the end).
@export var stream: AudioStream
## Trim for this song alone, in dB, so a loud mix and a quiet one sit level.
@export var gain_db := 0.0
