class_name AudioManager
extends Node
## Every sound of the game, as the "Audio" autoload: the menu music, the pitch
## ambience during a match, the sounds of the match (ball, whistle, cheers,
## steps), the coach's chimes, rewards, a click for every button, and the
## coach's short voice (bundled French recordings with system fallback).
## Music, sounds and voice can each be turned off (user://settings.json).
## Screens find it with AudioManager.find(node); without it (tests) they stay silent.

const DEFAULT_SETTINGS_PATH := "user://settings.json"
const SOUND_DIR := "res://assets/audio/"

## Where the on/off settings are kept (tests point it elsewhere).
var settings_path := DEFAULT_SETTINGS_PATH
## {music, sounds, voice}: true = on.
var settings := {"music": true, "sounds": true, "voice": true}
## Values from data/audio.json.
var tuning: Dictionary
## Every sound name played, and every text said, latest last (tests read them).
var played: Array[String] = []
var spoken: Array[String] = []
## Says a text; replaced in tests. Default: the system's text-to-speech.
var speaker: Callable

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _voice_id := ""
var _recordings := {}
var _narrator: AudioStreamPlayer
var _next_line := ""


## The game's AudioManager, or null (tests, tools).
static func find(from: Node) -> AudioManager:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().root.get_node_or_null("Audio") as AudioManager


func _init() -> void:
	tuning = GameData.read("audio.json")
	speaker = _speak_coach


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_recordings = GameData.read("coach_voice.json")
	_narrator = AudioStreamPlayer.new()
	_narrator.volume_db = -2.0
	add_child(_narrator)
	_narrator.finished.connect(_continue_voice)
	for i in int(tuning["players"]):
		var p := AudioStreamPlayer.new()
		p.volume_db = float(tuning["sfx_db"])
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = float(tuning["music_db"])
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	_ambience.volume_db = float(tuning["ambience_db"])
	add_child(_ambience)
	get_tree().node_added.connect(_on_node_added)
	# A goal's cheer over the crowd, a shout and a kick could clip: a limiter
	# on the master bus keeps every peak under the ceiling.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = float(tuning.get("master_ceiling_db", -1.0))
	AudioServer.add_bus_effect(0, limiter, 0)
	_find_voice()


## The system's French voice. A browser lists its voices a moment after the
## page opens: looked for again before speaking while none was found.
func _find_voice() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		var voices := DisplayServer.tts_get_voices_for_language(String(tuning["voice_language"]))
		if not voices.is_empty():
			_voice_id = voices[0]


## Reads the on/off settings.
func load_settings() -> void:
	var saved := SaveSystem.read_json(settings_path)
	for key: String in settings:
		settings[key] = bool(saved.get(key, true))


## Turns music, sounds or voice on or off, and keeps it.
func set_option(key: String, on: bool) -> void:
	settings[key] = on
	SaveSystem.write_json(settings_path, settings)
	if key == "music" and _music != null:
		if on and _music.stream != null:
			_music.play()
		elif not on:
			_music.stop()
	if key == "sounds" and not on and _ambience != null:
		_ambience.stop()
	if key == "voice" and not on:
		stop_voice()


func _stream(name: String) -> AudioStream:
	if not _streams.has(name):
		var path := SOUND_DIR + name + ".wav"
		_streams[name] = load(path) if ResourceLoader.exists(path) else null
	return _streams[name]


## Plays one sound (assets/audio/<name>.wav), `db` louder or softer,
## `pitch` higher or lower (1 = as made).
func play(name: String, db := 0.0, pitch := 1.0) -> void:
	if not bool(settings["sounds"]):
		return
	played.append(name)
	var stream := _stream(name)
	if stream == null or _pool.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	p.volume_db = float(tuning["sfx_db"]) + db + float(tuning["event_db"].get(name, 0.0))
	p.pitch_scale = pitch
	p.play()


## A teammate's shout (assets/audio/calls/<key>.ogg). Not over the coach.
func shout(key: String, pitch := 1.0) -> void:
	if not bool(settings["sounds"]) or is_speaking():
		return
	played.append("call:" + key)
	var name := "calls/" + key
	if not _streams.has(name):
		var path := SOUND_DIR + name + ".ogg"
		_streams[name] = load(path) if ResourceLoader.exists(path) else null
	var stream: AudioStream = _streams[name]
	if stream == null or _pool.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	p.volume_db = float(tuning["sfx_db"]) + float(tuning["call_db"])
	p.pitch_scale = pitch
	p.play()


## True while the coach is speaking (a recorded line).
func is_speaking() -> bool:
	return _narrator != null and _narrator.playing


## Pitch ambience follows the game: `level` 0 (calm) to 1 (a chance, a goal).
func ambience_level(level: float, delta: float) -> void:
	if _ambience == null:
		return
	var swing: Array = tuning["ambience_swing_db"]
	var wanted := float(tuning["ambience_db"]) + lerpf(float(swing[0]), float(swing[1]), clampf(level, 0.0, 1.0))
	_ambience.volume_db = lerpf(_ambience.volume_db, wanted, 1.0 - exp(-delta * float(tuning["ambience_follow"])))


## The sounds of one match event (data/audio.json "events").
func play_event(event: Dictionary) -> void:
	var type := String(event.get("type", ""))
	if type == "call":
		shout(String(event["call"]), float(event.get("pitch", 1.0)))
		return
	if type in ["pass", "shot"]:
		# Every kick a little different (fixed by its time, not random).
		var vary := 0.92 + 0.16 * fposmod(float(event.get("t", 0.0)) * 7.31, 1.0)
		play("kick_soft" if type == "pass" else "kick_hard", 0.0, vary)
		return
	if type == "restart":
		if String(event.get("kind", "")) in (tuning["restart_whistle"] as Array):
			play("whistle_short")
		return
	for name: String in tuning["events"].get(type, []):
		play(name)


## The chime of a coach message ("prompt", "praise", "card"...).
func play_coach(kind: String) -> void:
	var name := String(tuning["coach"].get(kind, ""))
	if not name.is_empty():
		play(name)


## The menu music (portrait screens).
func menu_music() -> void:
	_loop(_ambience, null)
	if bool(settings["music"]):
		_loop(_music, _stream("menu_music"))
	else:
		_music.stream = _stream("menu_music")


## The pitch ambience (match): the music stops.
func match_ambience() -> void:
	_music.stop()
	if bool(settings["sounds"]):
		_loop(_ambience, _stream("ambience"))


func _loop(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if player == null:
		return
	if stream == null:
		player.stop()
		return
	if player.stream == stream and player.playing:
		return
	var wav := stream as AudioStreamWAV
	if wav != null and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	player.stream = stream
	player.play()


## Says `text` with the coach's voice, cutting what was being said.
func say(text: String) -> void:
	if not bool(settings["voice"]) or text.strip_edges().is_empty():
		return
	spoken.append(text)
	speaker.call(text)


## Stops the voice (pause, end of match).
func stop_voice() -> void:
	_next_line = ""
	if is_instance_valid(_narrator) and _narrator.is_inside_tree():
		_narrator.stop()
	if not _voice_id.is_empty():
		DisplayServer.tts_stop()


## True when the phone has a French voice.
func has_voice() -> bool:
	return not _recordings.is_empty() or not _voice_id.is_empty()


func _continue_voice() -> void:
	if not _next_line.is_empty():
		_speak_coach(_next_line)


func _speak_coach(text: String) -> void:
	stop_voice()
	var key := text.strip_edges()
	if not _recordings.has(key):
		for line: String in _recordings:
			if key.begins_with(line + " ") and _recordings.has(key.substr(line.length() + 1)):
				_next_line = key.substr(line.length() + 1)
				key = line
				break
	if _recordings.has(key):
		_narrator.stream = load(_recordings[key])
		_narrator.play()
		return
	# Custom exercise text may not have a recorded line.
	_speak_with_system(text)


func _speak_with_system(text: String) -> void:
	if _voice_id.is_empty():
		_find_voice()
	if _voice_id.is_empty():
		return
	DisplayServer.tts_speak(text, _voice_id, int(tuning["voice_volume"]), float(tuning["voice_pitch"]),
		float(tuning["voice_rate"]), 0, true)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(play.bind("click", 0.0))
