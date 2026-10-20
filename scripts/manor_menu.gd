extends CanvasLayer
## The restore screen for one Manor room: its tiers, what each gives, the notes found so far and a button to restore
## the next tier. Works with mouse, keyboard and pad (A restores, B leaves).

signal restored(room_id: String)

const Sfx := preload("res://scripts/sfx.gd")

var _root: Control
var _title: Label
var _blurb: Label
var _coin: Label
var _tiers: VBoxContainer
var _notes: Label
var _restore: Button
var _leave: Button
var _meta: RefCounted
var _room: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 18
	add_to_group(&"modal_menus")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.0, 0.04, 0.8)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(720.0, 0.0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	_title = _label(box, 38, Color(0.95, 0.85, 0.6))
	_blurb = _label(box, 18, Color(0.8, 0.78, 0.85))
	_coin = _label(box, 20, Color(1.0, 0.85, 0.35))
	_tiers = VBoxContainer.new()
	_tiers.add_theme_constant_override("separation", 8)
	box.add_child(_tiers)
	_notes = _label(box, 16, Color(0.7, 0.62, 0.85))
	_restore = Button.new()
	_restore.add_theme_font_size_override("font_size", 20)
	_restore.custom_minimum_size = Vector2(0.0, 46.0)
	_restore.pressed.connect(_on_restore)
	box.add_child(_restore)
	_leave = Button.new()
	_leave.text = "Leave"
	_leave.add_theme_font_size_override("font_size", 18)
	_leave.pressed.connect(close)
	box.add_child(_leave)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open(room: Dictionary, meta: RefCounted) -> void:
	_room = room
	_meta = meta
	_refresh()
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


func _refresh() -> void:
	var id := str(_room["id"])
	var tier: int = _meta.tier_of(id)
	var list: Array = _room["tiers"]
	_title.text = str(_room["name"]).to_upper()
	_blurb.text = str(_room["blurb"])
	_coin.text = "Coin at the Manor: %d" % _meta.coin
	for child in _tiers.get_children():
		child.queue_free()
	var found: Array[String] = []
	for i in list.size():
		var t: Dictionary = list[i]
		var mark := "[x]"
		var cost := ""
		var color := Color(0.65, 0.85, 0.65)
		if i == tier:
			mark = ">>"
			cost = "   (%d coin)" % int(t["cost"])
			color = Color(1.0, 0.9, 0.6)
		elif i > tier:
			mark = "[ ]"
			cost = "   (%d coin)" % int(t["cost"])
			color = Color(0.6, 0.6, 0.66)
		var row := _label(_tiers, 18, color)
		row.text = "%s  %d. %s: %s%s" % [mark, i + 1, str(t["name"]), str(t["perk"]), cost]
		if i < tier:
			found.append("- " + str(t["note"]))
	_notes.text = "Found here:\n" + "\n".join(found) if not found.is_empty() else "Nothing found here yet."
	var nxt: Dictionary = _meta.next_tier(id)
	_restore.visible = not nxt.is_empty()
	if not nxt.is_empty():
		var affordable: bool = _meta.can_restore(id)
		_restore.disabled = not affordable
		_restore.text = (
			"Restore: %s (%d coin)" % [str(nxt["name"]), int(nxt["cost"])] if affordable
			else "Not enough coin: need %d, have %d" % [int(nxt["cost"]), _meta.coin])
		if not _meta.tier_ready(id):  # it teaches an ability that is not built yet
			_restore.text = "%s: coming in a later build" % str(nxt["name"])
		(_restore if affordable else _leave).grab_focus.call_deferred()
	else:
		_leave.grab_focus.call_deferred()


func _on_restore() -> void:
	var id := str(_room["id"])
	if _meta.restore(id):
		Sfx.play(self, &"wave", -6.0)
		restored.emit(id)
		_refresh()


func _label(parent: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
