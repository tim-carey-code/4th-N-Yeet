class_name MusicPlaylist
extends Resource
## The match soundtrack: the songs and how they are mixed
## (data/audio/match_playlist.tres). To add a song, drop the .ogg in
## assets/audio/music/ (loop off in its import), then add a MusicTrack row.

@export var tracks: Array[MusicTrack] = []
## Seconds the end of one song overlaps the start of the next. Guess.
@export_range(0.0, 10.0) var crossfade_sec := 3.0
## Level of the whole soundtrack under the crowd and hit sounds, in dB. The
## songs have vocals, so they sit well down. Guess; Tim to tune by ear.
@export_range(-40.0, 0.0) var level_db := -10.0
## Seconds the "Now playing" toast stays up. Guess.
@export_range(0.0, 10.0) var toast_sec := 4.0
