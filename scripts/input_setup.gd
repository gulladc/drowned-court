extends Node
## Registers every gameplay input action in code so keyboard, mouse and
## controller bindings live in one place. Gameplay code must only ever use
## action names (Input.is_action_pressed("attack")), never raw keys or buttons.
## Later we can move these into project.godot / a rebinding menu.


func _ready() -> void:
	_add_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action("move_up", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action("move_down", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action("aim_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action("aim_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add_action("aim_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add_action("aim_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add_action("attack", [_key(KEY_J), _mouse(MOUSE_BUTTON_LEFT), _button(JOY_BUTTON_X)])
	_add_action("dash", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add_action("ability_1", [_key(KEY_Q), _mouse(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_B)])
	_add_action("pause", [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)])
	_add_action("ability_2", [_key(KEY_E), _button(JOY_BUTTON_Y)])
	_add_action("interact", [_key(KEY_E), _button(JOY_BUTTON_Y)])  # the Manor's rooms (ability_2 is only used in a run)
	# Godot's built-in UI actions can come without pad confirm/cancel, so menus (pacts, pause) could not be
	# confirmed with a button. A confirms, B backs out.
	_add_action("ui_accept", [_button(JOY_BUTTON_A)])
	_add_action("ui_cancel", [_button(JOY_BUTTON_B)])


func _add_action(action: StringName, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
	for ev in events:
		InputMap.action_add_event(action, ev)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


func _button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e
