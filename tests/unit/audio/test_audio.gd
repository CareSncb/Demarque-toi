extends "res://tests/unit/unit_test.gd"
## Step 9: sounds made by tools/make_sounds.gd, played at the right moments of
## the match, settings that switch music, sounds and voice off and stay off,
## and the coach's voice saying the messages shown.

const SETTINGS := "user://test_audio_settings.json"


func before_each() -> void:
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


func _manager() -> AudioManager:
	var audio := AudioManager.new()
	audio.settings_path = SETTINGS
	audio.speaker = func(_text: String) -> void: pass
	tree.root.add_child(audio)
	return audio


func test_every_sound_exists() -> void:
	var tune := GameData.read("audio.json")
	var names := {"menu_music": true, "ambience": true, "step": true, "click": true, "star": true, "reward": true,
		"whistle_short": true}
	for list: Array in (tune["events"] as Dictionary).values():
		for name: String in list:
			names[name] = true
	for name: String in (tune["coach"] as Dictionary).values():
		names[name] = true
	for name: String in names:
		var stream: AudioStream = load(AudioManager.SOUND_DIR + name + ".wav")
		assert_true(stream != null and stream.get_length() > 0.03, "%s.wav is there" % name)
	var music: AudioStream = load(AudioManager.SOUND_DIR + "menu_music.wav")
	assert_true(music.get_length() >= 15.0, "the menu music lasts long enough to loop gently")


func test_events_settings_and_voice() -> void:
	var audio := _manager()
	audio.play_event({"type": "goal", "t": 1.0})
	assert_eq(audio.played, ["whistle_short", "cheer"] as Array[String], "a goal: the whistle and the cheer")
	audio.played.clear()
	audio.play_event({"type": "restart", "kind": "kickoff"})
	audio.play_event({"type": "restart", "kind": "kick_in"})
	audio.play_event({"type": "possession_change"})
	assert_eq(audio.played, ["whistle_short"] as Array[String], "the whistle for a kick-off only")
	audio.play_coach("praise")
	audio.play_coach("explain")
	assert_eq(audio.played.back(), "praise", "a praise has its chime, an explanation none")
	var said: Array[String] = []
	audio.speaker = func(text: String) -> void: said.append(text)
	audio.say("Démarque-toi !")
	assert_eq(said, ["Démarque-toi !"] as Array[String], "the voice says the message")

	audio.set_option("sounds", false)
	audio.set_option("voice", false)
	audio.played.clear()
	audio.play("kick_soft")
	audio.say("Reviens défendre !")
	assert_true(audio.played.is_empty(), "sounds off: silent")
	assert_eq(said.size(), 1, "voice off: nothing said")
	var again := AudioManager.new()
	again.settings_path = SETTINGS
	again.load_settings()
	assert_false(bool(again.settings["sounds"]), "sounds stay off next time")
	assert_false(bool(again.settings["voice"]), "voice stays off next time")
	assert_true(bool(again.settings["music"]), "music was left on")
	again.free()
	audio.free()


func test_the_match_is_heard_and_the_coach_speaks() -> void:
	var audio: AudioManager = tree.root.get_node_or_null("Audio")
	assert_true(audio != null, "the Audio autoload is there")
	if audio == null:
		return
	var old_path := audio.settings_path
	var old_settings := audio.settings.duplicate()
	audio.settings = {"music": true, "sounds": true, "voice": true}
	audio.played.clear()
	audio.spoken.clear()
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_audio_trophies.json"
	screen.championship.path = "user://test_audio_league.json"
	screen.history.path = "user://test_audio_history.json"
	screen.moments.path = "user://test_audio_moments.dat"
	screen.configure("Léa", "LEFT", 5)
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	for _i in 60 * 30:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 60.0)
		if audio.played.has("kick_soft"):
			break
	note("heard: %s" % str(audio.played.slice(0, 12)))
	assert_true(audio.played.has("whistle_short"), "the kick-off whistle")
	assert_true(audio.played.has("kick_soft"), "passes are heard")
	audio.played.clear()
	screen.coach.message.emit("Démarque-toi !", 1, "prompt")
	screen.resume_correction()
	screen.coach.message.emit("Tu es caché derrière un adversaire.", 1, "explain")
	assert_eq(audio.spoken, ["Démarque-toi !", "Tu es caché derrière un adversaire."] as Array[String], "the coach says what it shows")
	assert_eq(audio.played, ["hint"] as Array[String], "a short prompt has its chime")
	screen._set_paused(true)
	screen._set_paused(false)

	var first_pass := -1.0
	for e: Dictionary in screen.manager.state.events:
		if e["type"] == "pass":
			first_pass = float(e["t"])
			break
	assert_true(first_pass >= 0.0 and screen.view_time >= first_pass, "a pass is heard once it is seen, not before")
	screen.free()
	audio.settings = old_settings
	audio.settings_path = old_path


func test_parent_settings_switch_the_sound() -> void:
	var audio := _manager()
	var screen := ParentScreen.new()
	screen.history.path = "user://test_audio_parent_history.json"
	screen.moments.path = "user://test_audio_parent_moments.dat"
	screen.gate.path = "user://test_audio_parent_gate.json"
	screen.audio = audio
	tree.root.add_child(screen)
	screen.show_tab("code")
	assert_eq(screen.sound_switches.size(), 3, "music, sounds and voice")
	assert_eq((screen.sound_switches["music"] as Button).text, GameData.text("parent.yes"), "music is on")
	(screen.sound_switches["music"] as Button).pressed.emit()
	assert_false(bool(audio.settings["music"]), "one touch turns the music off")
	assert_eq((screen.sound_switches["music"] as Button).text, GameData.text("parent.no"), "and the button says so")
	assert_false(bool(SaveSystem.read_json(SETTINGS).get("music", true)), "kept for next time")
	screen.free()
	audio.free()

func test_french_voice_pack_is_decodable() -> void:
	var clips := GameData.read("coach_voice.json")
	assert_true(clips.size() >= 67, "coach lines")
	for path: String in clips.values():
		var clip := load(path) as AudioStream
		assert_true(clip != null and clip.get_length() > 0.15, path)
