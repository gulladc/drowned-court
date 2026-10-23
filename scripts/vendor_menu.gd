extends CanvasLayer
## The butler's shop panel in the Sanctum (sanctum_shop.gd holds the stock and the rules). One row per item, locked
## items greyed with what restores them, then "send it home" and "go on". Mouse, keyboard and pad all work.

signal closed

const Sfx := preload("res://scripts/sfx.gd")

const GOLD := Color(1.0, 0.85, 0.35)

var _shop: Node
var _root: Control
var _header: Label
var _greeting: Label
var _purse: Label
var _list: VBoxContainer
var _bank: Button
var _leave: Button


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
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	_header = _text(box, 38, Color(0.9, 0.8, 0.95))
	_greeting = _text(box, 18, Color(0.7, 0.68, 0.76))
	_purse = _text(box, 22, GOLD)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)
	_text(box, 16, Color(0.62, 0.6, 0.68)).text = (
		"Coin you keep stays at risk: it goes home only from a Sanctum or with a victory.")
	_bank = _button(box, _on_bank)
	_leave = _button(box, _on_leave)
	_leave.text = "Go on to the altar"
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open(shop: Node) -> void:
	_shop = shop
	_header.text = str(shop.data.get("keeper", "The Butler"))
	_greeting.text = str(shop.data.get("greeting", ""))
	_refresh(0)
	_root.visible = true
	get_tree().paused = true


## Rebuilds the rows and puts focus back on row `focus` (or the nearest one that can still be bought).
func _refresh(focus: int) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var carried: int = _shop.slice.purse.carried
	_purse.text = "Carrying %d coin        %d at the Manor" % [carried, int(_shop.slice.meta.coin)]
	var rows: Array[Button] = []
	for id in _shop.shelf():
		var it: Dictionary = _shop.item(id)
		var row := _button(_list, _on_buy.bind(id, rows.size()))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(620.0, 44.0)
		if _shop.is_locked(id):
			row.text = "%s    restore the Servants' Quarters" % str(it["name"])
			row.disabled = true
		elif _shop.left(id) <= 0:
			row.text = "%s    sold out" % str(it["name"])
			row.disabled = true
		else:
			row.text = "%s    %s    %d coin" % [str(it["name"]), str(it["description"]), _shop.price(id)]
			if _shop.left(id) > 1:
				row.text += "  (%d left)" % _shop.left(id)
			row.disabled = not _shop.can_buy(id)
		rows.append(row)
	_bank.text = "Send %d coin home" % carried if carried > 0 else "Nothing to send home"
	_bank.disabled = carried <= 0
	var order: Array[Button] = []
	for i in rows.size():
		order.append(rows[(focus + i) % rows.size()])
	order += [_bank, _leave]
	for b in order:
		if not b.disabled:
			b.grab_focus.call_deferred()
			return


func _on_buy(id: String, row: int) -> void:
	if _shop.buy(id):
		Sfx.play(self, &"pickup", -6.0)
		_refresh(row)


func _on_bank() -> void:
	var sent: int = _shop.bank()
	if sent > 0:
		Sfx.play(self, &"ui")
		_greeting.text = "\"%d coin, sent up to the house. I will see it entered.\"" % sent
	_refresh(0)
	_leave.grab_focus.call_deferred()


func _on_leave() -> void:
	Sfx.play(self, &"ui")
	_root.visible = false
	# Unpause after this frame so the A press that confirmed is not also read as a dash.
	get_tree().set_deferred("paused", false)
	closed.emit()


func _text(box: Container, size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)
	return label


func _button(box: Container, handler: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(320.0, 44.0)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(handler)
	box.add_child(button)
	return button
