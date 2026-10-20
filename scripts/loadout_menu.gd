extends CanvasLayer
## The Blood Basin's screen: choose which unlocked ability goes on each of the two ability buttons. Picking one that is
## already on the other button swaps them. Saved at once (meta.gd set_loadout). Lists the abilities still to be learnt
## and where. Works with mouse, keyboard and pad (A picks, B leaves).

const Sfx := preload("res://scripts/sfx.gd")
const SLOT_KEYS: Array[String] = ["Q, right click or pad B", "E or pad Y"]
const EQUIPPED_COLOR := Color(1.0, 0.45, 0.45)

var _root: Control
var _rows: Array[HBoxContainer] = []
var _info: Label
var _locked: Label
var _done: Button
var _meta: RefCounted


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 18
	add_to_group(&"modal_menus")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.0, 0.02, 0.82)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(760.0, 0.0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	_label(box, 38, Color(1.0, 0.6, 0.6)).text = "THE BLOOD BASIN"
	_label(box, 18, Color(0.8, 0.78, 0.85)).text = "Choose the two abilities you carry into the cellar."
	for slot in SLOT_KEYS.size():
		_label(box, 18, Color(0.95, 0.85, 0.6)).text = "Ability %d   (%s)" % [slot + 1, SLOT_KEYS[slot]]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		_rows.append(row)
	_info = _label(box, 17, Color(0.85, 0.82, 0.9))
	_info.custom_minimum_size = Vector2(0.0, 52.0)
	_locked = _label(box, 15, Color(0.6, 0.58, 0.66))
	_done = Button.new()
	_done.text = "Done"
	_done.add_theme_font_size_override("font_size", 18)
	_done.pressed.connect(close)
	box.add_child(_done)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open(meta: RefCounted) -> void:
	_meta = meta
	_refresh(0, str(_meta.loadout[0]))
	_root.visible = true
	get_tree().paused = true
	Sfx.play(self, &"ui")


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	Sfx.play(self, &"ui")
	# Unpause after this frame so the press that closed the menu is not also read as a dash.
	get_tree().set_deferred("paused", false)


func _unhandled_input(event: InputEvent) -> void:
	if _root.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Rebuilds the two rows of ability buttons and focuses the one for (`focus_slot`, `focus_id`).
func _refresh(focus_slot: int, focus_id: String) -> void:
	var open_ids: Array[String] = _meta.unlocked_ability_ids()
	for slot in _rows.size():
		for child in _rows[slot].get_children():
			_rows[slot].remove_child(child)
			child.queue_free()
		for id in open_ids:
			var button := Button.new()
			var chosen: bool = str(_meta.loadout[slot]) == id
			button.text = ("•  %s" if chosen else "%s") % str(_meta.ability_info(id)["name"])
			button.toggle_mode = true
			button.button_pressed = chosen
			if chosen:  # the pressed style alone is too close to the plain one
				for key in [&"font_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
					button.add_theme_color_override(key, EQUIPPED_COLOR)
			button.add_theme_font_size_override("font_size", 18)
			button.custom_minimum_size = Vector2(180.0, 42.0)
			button.pressed.connect(_pick.bind(slot, id))
			button.focus_entered.connect(_describe.bind(id))
			button.mouse_entered.connect(_describe.bind(id))
			_rows[slot].add_child(button)
			if slot == focus_slot and id == focus_id:
				button.grab_focus.call_deferred()
	_describe(focus_id)
	_locked.text = _locked_text()


func _pick(slot: int, id: String) -> void:
	var picked: Array = _meta.loadout.duplicate()
	var other := 1 - slot
	if str(picked[other]) == id:
		picked[other] = picked[slot]  # already on the other button: swap them
	picked[slot] = id
	_meta.set_loadout(picked)
	Sfx.play(self, &"ui")
	_refresh(slot, id)


func _describe(id: String) -> void:
	var def: Dictionary = _meta.ability_info(id)
	var line := "%s   %d Blood, %.1f s cooldown.   %s" % [
		str(def["name"]), int(def["cost"]), float(def["cooldown"]), str(def["description"])]
	if str(def.get("aim", "")) == "hold":
		line += " Hold the button to aim, release to throw."
	_info.text = line


## Every ability a Manor room teaches that is not unlocked yet, and where it is learnt.
func _locked_text() -> String:
	var open_ids: Array[String] = _meta.unlocked_ability_ids()
	var lines: Array[String] = []
	for room: Dictionary in _meta.rooms():
		var tiers: Array = room["tiers"]
		for i in tiers.size():
			for id in (tiers[i] as Dictionary).get("unlock_abilities", []):
				if open_ids.has(str(id)):
					continue
				var built: bool = _meta.ability_info(str(id)).has("kind")
				lines.append("%s: %s, tier %d%s" % [
					str(_meta.ability_info(str(id)).get("name", id)), str(room["name"]), i + 1,
					"" if built else " (coming in a later build)"])
	return "Not yet learnt:\n" + "\n".join(lines) if not lines.is_empty() else "Every ability is learnt."


func _label(parent: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
