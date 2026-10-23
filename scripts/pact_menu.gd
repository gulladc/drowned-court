extends CanvasLayer
## The Sanctum's pact offer: three cards, each a boon, a curse and a sanity cost. Works with mouse, keyboard and pad.

signal chosen(pact: Dictionary)
signal reroll_requested

const Sfx := preload("res://scripts/sfx.gd")
const SanityRules := preload("res://scripts/sanity.gd")

var _row: HBoxContainer
var _header: Label
var _root: Control
var _first: Button
var _decline: Button
var _reroll: Button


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
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)
	_header = Label.new()
	_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header.add_theme_font_size_override("font_size", 38)
	_header.add_theme_color_override("font_color", Color(0.9, 0.8, 0.95))
	box.add_child(_header)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 18)
	box.add_child(_row)
	_decline = Button.new()
	_decline.text = "Take no pact"
	_decline.add_theme_font_size_override("font_size", 18)
	_decline.pressed.connect(_pick.bind({}))
	box.add_child(_decline)
	_reroll = Button.new()  # the butler's reroll (sanctum_shop.gd), when he offers one
	_reroll.add_theme_font_size_override("font_size", 18)
	_reroll.pressed.connect(func() -> void: reroll_requested.emit())
	box.add_child(_reroll)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


## Shows the cards. Each cost is previewed at the player's current sanity, because losses grow as the mind empties.
## A pact that would use up all remaining sanity is greyed out, unless the final stand is still available: then it can
## be taken on purpose and the mind empties into the fight with the Hollow Self. Declining is always allowed
## (empty dictionary). `reroll` is the butler's offer to reroll the cards ({text, ok}, or {} for none).
func offer(pacts: Array, sanity: SanityRules, can_unmoor := false, reroll := {}) -> void:
	for child in _row.get_children():
		child.queue_free()
	_header.text = "Choose a pact          Sanity %d  (%s)" % [int(sanity.value), str(sanity.state["label"])]
	_first = null
	for pact: Dictionary in pacts:
		var base := float(pact["sanity_cost"])
		var real := sanity.effective_loss(base)
		var cost := "Sanity cost: %d" % roundi(real)
		if roundi(real) != roundi(base):
			cost += "  (%d base)" % int(base)
		var too_much := real >= sanity.value
		if too_much and can_unmoor:
			cost += "\nThis will unmoor you: you must fight your Hollow Self."
		elif too_much:
			cost += "\nYour mind could not bear it."
		var card := Button.new()
		card.custom_minimum_size = Vector2(300.0, 250.0)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 18)
		card.text = "%s\n%s\n\nBOON\n%s\n\nCURSE\n%s\n\n%s" % [
			str(pact["name"]).to_upper(), pact["patron"], pact["boon"], pact["curse"], cost]
		card.disabled = too_much and not can_unmoor
		if too_much and can_unmoor:
			card.modulate = Color(0.85, 0.7, 1.0)
		card.pressed.connect(_pick.bind(pact))
		_row.add_child(card)
		if _first == null and not card.disabled:
			_first = card
	_reroll.visible = not reroll.is_empty()
	_reroll.text = str(reroll.get("text", ""))
	_reroll.disabled = not bool(reroll.get("ok", false))
	_root.visible = true
	get_tree().paused = true
	if _first != null:
		_first.grab_focus()
	else:
		_decline.grab_focus()


func _pick(pact: Dictionary) -> void:
	Sfx.play(self, &"ui")
	_root.visible = false
	# Unpause after this frame so the A press that confirmed the pact is not also read as a dash.
	get_tree().set_deferred("paused", false)
	chosen.emit(pact)
