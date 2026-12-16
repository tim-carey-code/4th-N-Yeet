# Tests for MusicLoop, the menu and in-match songs.
extends GdUnitTestSuite

const MENU_SONG := preload("res://assets/audio/music/main_menu.ogg")
const GAME_SONG := preload("res://assets/audio/music/in_game_loop.ogg")


func test_plays_on_music_bus_and_loops() -> void:
	var music := auto_free(MusicLoop.new()) as MusicLoop
	music.stream = MENU_SONG
	add_child(music)
	assert_str(String((music.get_node("Player") as AudioStreamPlayer).bus)).is_equal("Music")
	assert_bool(MENU_SONG.loop).is_true()


func test_both_songs_exist() -> void:
	assert_float(MENU_SONG.get_length()).is_greater(10.0)
	assert_float(GAME_SONG.get_length()).is_greater(10.0)


func test_main_menu_carries_the_song() -> void:
	var menu := auto_free(load("res://scenes/menus/main_menu.tscn").instantiate()) as MainMenu
	add_child(menu)
	assert_object(menu.get_node_or_null("Music")).is_not_null()


func test_main_menu_can_skip_the_song() -> void:
	var menu := auto_free(load("res://scenes/menus/main_menu.tscn").instantiate()) as MainMenu
	menu.with_music = false
	add_child(menu)
	assert_object(menu.get_node_or_null("Music")).is_null()


func test_victory_song_plays_only_when_the_human_wins() -> void:
	var scene := load("res://scenes/match/hud/end_of_game_screen.tscn")
	var screen := auto_free(scene.instantiate()) as EndOfGameScreen
	add_child(screen)
	screen.human_team = 0
	screen.show_result(21, 14)
	assert_object(screen.get_node_or_null("VictorySong")).is_not_null()
	screen.show_result(7, 14)
	await get_tree().process_frame
	assert_bool(is_instance_valid(screen.get_node_or_null("VictorySong"))).is_false()
	screen.human_team = -1
	screen.show_result(21, 14)
	assert_object(screen.get_node_or_null("VictorySong")).is_null()
