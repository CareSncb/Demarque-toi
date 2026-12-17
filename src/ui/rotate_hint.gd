extends CanvasLayer
## In a web page on a phone or tablet: the page cannot turn the screen itself,
## so a full-screen card asks the child to turn the device the right way
## (menus upright, the match sideways). Hidden everywhere else.

var _card := ColorRect.new()
var _label := Label.new()
var _wanted := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	_card.color = Color("#13243a")
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_color", Color("#ffd23f"))
	_card.add_child(_label)
	_card.hide()
	set_process(ScreenOrientation.asks_to_turn())


func _process(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var wrong := ScreenOrientation.wrong_way(Vector2(DisplayServer.window_get_size()))
	_card.visible = wrong
	if wrong and _wanted != ScreenOrientation.wanted:
		_wanted = ScreenOrientation.wanted
		_label.text = GameData.text("web.turn_landscape" if _wanted == DisplayServer.SCREEN_LANDSCAPE else "web.turn_portrait")
	_label.size = size
