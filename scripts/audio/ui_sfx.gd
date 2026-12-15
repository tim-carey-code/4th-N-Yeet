class_name UiSfx
extends RefCounted
## Shared button sounds. The UI can still play feedback while the match is paused.
## The UiFx autoload plays the focus cue on every focus move; a cue asked for
## twice within DEDUPE_MSEC plays once, so screens that also bind their own
## focus sound do not double it.

const DEDUPE_MSEC := 40

static var _last_played_msec: Dictionary = {}

static func bind_focus(button: BaseButton) -> void:
	button.focus_entered.connect(play.bind(&"ui_focus"))


static func bind(button: BaseButton, pressed_cue: StringName = &"ui_confirm") -> void:
	bind_focus(button)
	button.pressed.connect(play.bind(pressed_cue))


## Forgets recent plays, so the next play of any cue is never dropped. For tests.
static func clear_recent() -> void:
	_last_played_msec.clear()


static func play(cue_id: StringName) -> void:
	var now := Time.get_ticks_msec()
	if _last_played_msec.has(cue_id) and now - int(_last_played_msec[cue_id]) < DEDUPE_MSEC:
		return
	_last_played_msec[cue_id] = now
	if not AudioService.get_tree().paused:
		AudioService.play_sfx(cue_id)
		return

	# The normal one-shot voices pause with the match. Keep an always-active
	# player for UI cues so a focus change cannot cut off a confirm or cancel.
	var catalog := AudioService.get_sfx_catalog()
	var cue := catalog.find_cue(cue_id)
	if cue == null or cue.stream == null:
		return
	var player := AudioService.get_node_or_null(^"PausedUiVoice") as AudioStreamPlayer
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = &"PausedUiVoice"
		player.bus = cue.bus
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		var stream := AudioStreamPolyphonic.new()
		stream.polyphony = catalog.max_voices
		player.stream = stream
		AudioService.add_child(player)
	if not player.playing:
		player.play()
	var playback := player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if playback != null:
		playback.play_stream(cue.stream, 0.0, cue.volume_db, 1.0,
				AudioServer.PLAYBACK_TYPE_DEFAULT, cue.bus)
