extends SceneTree
## Lists the clips of the football animation library with length and contact point.

func _initialize() -> void:
	var library: AnimationLibrary = load("res://assets/characters/animations/football_library.res")
	for clip in library.get_animation_list():
		var animation := library.get_animation(clip)
		print("%-22s %.2fs loop=%s contact=%s" % [clip, animation.length, animation.loop_mode != Animation.LOOP_NONE, str(animation.get_meta("contact", "-"))])
	quit()
