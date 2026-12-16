extends Control
## Title screen: the PixelLab key art with the game's name, and a blinking "Press Start".
## The art is drawn at its native pixel size (344x192) on a stage that is scaled by a whole number and centred,
## so every pixel stays square; the edges of the scene may be cropped to fill the window.
## Start, confirm, attack, dash or interact (keyboard, mouse or pad) fades out to the Manor.
## Art comes from tools/make_title_screen.py (docs: the Title screen section of CLAUDE.md).

const Sfx := preload("res://scripts/sfx.gd")
const BACKGROUND := preload("res://assets/ui/title_background.png")
const LOGO := preload("res://assets/ui/title_logo.png")
const PRESS_START := preload("res://assets/ui/press_start.png")
const NEXT_SCENE := "res://scenes/manor.tscn"
const START_ACTIONS: Array[StringName] = [&"ui_accept", &"pause", &"attack", &"dash", &"interact"]
const LOGO_TOP := 8  # px from the top of the native scene, as in tools/make_title_screen.py
const PROMPT_BOTTOM := 10  # px between "Press Start" and the bottom of the native scene
const FADE_IN := 1.2
const FADE_OUT := 0.6
const INPUT_DELAY := 0.4  # ignore input this long after the screen opens, so a held button does not skip it

var _stage: Control
var _prompt: TextureRect
var _fade: ColorRect
var _leaving := false
var _ready_for_input := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var backdrop := ColorRect.new()  # fills any bars around the stage with the scene's darkest color
	backdrop.color = Color8(10, 6, 17)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	_stage = Control.new()
	_stage.size = BACKGROUND.get_size()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_stage.add_child(_sprite(BACKGROUND, Vector2.ZERO))
	_stage.add_child(_sprite(LOGO, Vector2(floorf((_stage.size.x - LOGO.get_width()) / 2.0), LOGO_TOP)))
	_prompt = _sprite(
		PRESS_START,
		Vector2(
			floorf((_stage.size.x - PRESS_START.get_width()) / 2.0),
			_stage.size.y - PRESS_START.get_height() - PROMPT_BOTTOM
		)
	)
	_stage.add_child(_prompt)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	get_viewport().size_changed.connect(_fit_stage)
	_fit_stage()

	var fade_in := create_tween()
	fade_in.tween_property(_fade, "color:a", 0.0, FADE_IN)
	var blink := create_tween().set_loops()
	blink.tween_property(_prompt, "modulate:a", 0.15, 0.9).set_trans(Tween.TRANS_SINE)
	blink.tween_property(_prompt, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	get_tree().create_timer(INPUT_DELAY).timeout.connect(func() -> void: _ready_for_input = true)


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or not _ready_for_input or event.is_echo():
		return
	for action in START_ACTIONS:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_start()
			return


func _start() -> void:
	_leaving = true
	Sfx.play(self, &"ui")
	var fade_out := create_tween()
	fade_out.tween_property(_fade, "color:a", 1.0, FADE_OUT)
	fade_out.tween_callback(func() -> void: get_tree().change_scene_to_file(NEXT_SCENE))


## Scale the native-size stage by the smallest whole number that covers the window, and centre it.
func _fit_stage() -> void:
	var view: Vector2 = get_viewport_rect().size
	var factor: float = maxf(1.0, ceilf(maxf(view.x / _stage.size.x, view.y / _stage.size.y)))
	_stage.scale = Vector2(factor, factor)
	_stage.position = ((view - _stage.size * factor) / 2.0).floor()


func _sprite(texture: Texture2D, at: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = at
	rect.size = texture.get_size()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
