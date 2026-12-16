# Tests for the shuffled match soundtrack (PlaylistPlayer).
extends GdUnitTestSuite

const LIST := preload("res://data/audio/match_playlist.tres")


func _player(count: int) -> PlaylistPlayer:
	var list := MusicPlaylist.new()
	for i in count:
		var t := MusicTrack.new()
		t.title = "Song %d" % i
		t.stream = LIST.tracks[0].stream
		list.tracks.append(t)
	var p := auto_free(PlaylistPlayer.new()) as PlaylistPlayer
	p.playlist = list
	p.rng.seed = 7
	return p


func test_every_song_plays_once_per_round_and_no_repeat_across_rounds() -> void:
	var p := _player(4)
	var order: Array[int] = []
	for i in 40:
		order.append(p.next_index())
	for round_i in 10:
		var chunk := order.slice(round_i * 4, round_i * 4 + 4)
		chunk.sort()
		assert_array(chunk).is_equal([0, 1, 2, 3])
	for i in range(1, order.size()):
		assert_int(order[i]).is_not_equal(order[i - 1])


func test_one_song_playlist_repeats_it() -> void:
	var p := _player(1)
	assert_int(p.next_index()).is_equal(0)
	assert_int(p.next_index()).is_equal(0)


func test_starts_a_song_and_shows_its_title() -> void:
	var p := _player(2)
	var titles: Array[String] = []
	p.track_started.connect(func(t: String) -> void: titles.append(t))
	add_child(p)
	assert_int(titles.size()).is_equal(1)
	assert_str(p.current_title()).starts_with("Song")
	var toast := p.find_child("NowPlaying", true, false) as Label
	assert_str(toast.text).is_equal("NOW PLAYING: %s" % titles[0])


func test_moves_to_the_next_song_before_the_end() -> void:
	var p := _player(2)
	var titles: Array[String] = []
	p.track_started.connect(func(t: String) -> void: titles.append(t))
	add_child(p)
	var length := p.playlist.tracks[0].stream.get_length()
	p._process(length - p.playlist.crossfade_sec - 1.0)
	assert_int(titles.size()).is_equal(1)
	p._process(2.0)
	assert_int(titles.size()).is_equal(2)
	assert_str(titles[1]).is_not_equal(titles[0])


func test_shipped_playlist_has_songs() -> void:
	assert_int(LIST.tracks.size()).is_greater(0)
	for t in LIST.tracks:
		assert_str(t.title).is_not_empty()
		assert_object(t.stream).is_not_null()


func test_prompt_mob_songs_are_in_playlist_and_trimmed() -> void:
	var titles: Array[String] = []
	for t in LIST.tracks:
		titles.append(t.title)
		if t.title in ["Out of Network", "Screen Time", "Take Two"]:
			# Mastered at about -10 LUFS vs about -16 for the older songs.
			assert_float(t.gain_db).is_less(-3.0)
	for name in ["Out of Network", "Screen Time", "Take Two"]:
		assert_bool(titles.has(name)).is_true()
