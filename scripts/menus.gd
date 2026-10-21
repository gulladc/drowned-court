extends CanvasLayer
## Pause menu and death screen. Keyboard, mouse and controller all work (buttons use the built-in ui_* actions).
## Leaving a run from the pause menu (restart, back to the Manor, quit) abandons it, which loses the coin still carried:
## when there is any, a confirm panel says how much first.

const Sfx := preload("res://scripts/sfx.gd")

## Returns the coin a run would lose if abandoned now (the slice sets it); 0 or unset skips the confirm panel.
var coin_at_risk: Callable

var _pause_panel: Control
var _confirm_panel: Control
var _confirm_text: Label
var _confirm_first: Button
var _confirm_action: Callable
var _death_panel: Control
var _death_subtitle: Label
var _death_heading: Label
var _pause_first: Button
var _death_first: Button
var _death_retry: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_pause_panel = _build_panel("Paused", "")
	_death_panel = _build_panel("YOU DIED", "")
	_pause_first = _add_button(_pause_panel, "Resume", _resume)
	_add_button(_pause_panel, "Restart", _confirm.bind(_restart, "restart"))
	_add_button(_pause_panel, "Return to the Manor", _confirm.bind(_to_manor, "return to the Manor"))
	_add_button(_pause_panel, "Quit", _confirm.bind(_quit, "quit"))
	_confirm_panel = _build_panel("Abandon the run?", "")
	_confirm_text = _confirm_panel.get_meta("subtitle") as Label
	(_confirm_panel.get_meta("heading") as Label).add_theme_color_override("font_color", Color(0.85, 0.15, 0.2))
	_confirm_first = _add_button(_confirm_panel, "Stay", _cancel_confirm)
	_add_button(_confirm_panel, "Abandon", _accept_confirm)
	_confirm_panel.visible = false
	_death_first = _add_button(_death_panel, "Return to the Manor", _to_manor)
	_death_retry = _add_button(_death_panel, "Try again", _restart)
	_add_button(_death_panel, "Quit", _quit)
	_death_subtitle = _death_panel.get_meta("subtitle") as Label
	_death_heading = _death_panel.get_meta("heading") as Label
	_pause_panel.visible = false
	_death_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	for modal in get_tree().get_nodes_in_group(&"modal_menus"):
		if modal.is_open():
			return
	if _confirm_panel.visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_cancel_confirm()
		return
	if event.is_action_pressed("pause") and not _death_panel.visible:
		get_viewport().set_input_as_handled()
		if _pause_panel.visible:
			_resume()
		else:
			_pause()


## End-of-run panel: a heading, a few lines of text, a way back to the Manor and a retry button.
func show_result(title: String, subtitle: String, color: Color, button_text: String) -> void:
	_death_heading.text = title
	_death_heading.add_theme_color_override("font_color", color)
	_death_subtitle.text = subtitle
	_death_retry.text = button_text
	_death_panel.visible = true
	get_tree().paused = true
	_death_first.grab_focus()


func _pause() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = true
	_pause_panel.visible = true
	_pause_first.grab_focus()
	Sfx.play(self, &"ui")


func _resume() -> void:
	_pause_panel.visible = false
	get_tree().paused = false
	Sfx.play(self, &"ui")


## Runs `action` at once when leaving loses nothing, else asks first, naming the coin that would be lost.
func _confirm(action: Callable, verb: String) -> void:
	var risk := int(coin_at_risk.call()) if coin_at_risk.is_valid() else 0
	if risk <= 0:
		action.call()
		return
	_confirm_action = action
	_confirm_text.text = (
		"If you %s now, the %d coin you are carrying is lost.\nCoin the Sanctum already sent home is safe." % [verb, risk])
	_pause_panel.visible = false
	_confirm_panel.visible = true
	_confirm_first.grab_focus()
	Sfx.play(self, &"ui")


func _cancel_confirm() -> void:
	_confirm_panel.visible = false
	_pause_panel.visible = true
	_pause_first.grab_focus()
	Sfx.play(self, &"ui")


func _accept_confirm() -> void:
	_confirm_panel.visible = false
	_confirm_action.call()


func _restart() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()


func _to_manor() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/manor.tscn")


func _quit() -> void:
	get_tree().quit()


func _build_panel(title: String, subtitle: String) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.0, 0.04, 0.72)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 56)
	var heading_color := Color(0.85, 0.15, 0.2) if title == "YOU DIED" else Color(0.9, 0.85, 0.95)
	heading.add_theme_color_override("font_color", heading_color)
	box.add_child(heading)
	var sub := Label.new()
	sub.text = subtitle
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	box.add_child(sub)
	root.set_meta("subtitle", sub)
	root.set_meta("heading", heading)
	root.set_meta("box", box)
	return root


func _add_button(panel: Control, text: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(240.0, 44.0)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(handler)
	(panel.get_meta("box") as VBoxContainer).add_child(button)
	return button
