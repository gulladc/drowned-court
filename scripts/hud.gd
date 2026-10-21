extends Control
## The run's HUD, one cluster at the bottom centre of the screen: the health globe (left), the Blood globe
## (right), and between them the sanity bar, the two ability boxes and the dash meter. slice.gd builds it and feeds
## it every frame; a hallucination can make the health globe lie (set_health_fill / set_health_text).

const GLOBE := 112.0
const GLOBE_GAP := 14.0  # between a globe and the bars in the middle
const MARGIN := 16.0
const CENTER_W := 340.0
const SLOT_W := 166.0
const SLOT_H := 30.0
const HEALTH_COLOR := Color(0.7, 0.09, 0.12)
const BLOOD_COLOR := Color(0.62, 0.04, 0.32)
const KEYS: Array[String] = ["Q", "E"]  # keyboard key per ability slot; the help line lists mouse and pad buttons

var _abilities: Node
var _hp_mat: ShaderMaterial
var _hp_label: Label
var _blood_mat: ShaderMaterial
var _blood_label: Label
var _sanity_fill: ColorRect
var _sanity_label: Label
var _dash_fill: ColorRect
var _slot_fills: Array[ColorRect] = []
var _slot_labels: Array[Label] = []
var _slot_costs: Array[Label] = []


func setup(abilities: Node) -> void:
	_abilities = abilities
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)  # anchors alone leave it 0x0, pinning everything off screen
	mouse_filter = MOUSE_FILTER_IGNORE
	# Everything sits in one cluster at the bottom centre, so one glance reads it all: the health globe, then (from the
	# top down) the sanity readout and bar, the ability boxes and the dash meter, then the Blood globe.
	var bottom := Vector2(0.5, 1.0)
	var hp := _globe(bottom, Vector2(-CENTER_W / 2.0 - GLOBE_GAP - GLOBE, -MARGIN - GLOBE), HEALTH_COLOR, "Health")
	_hp_mat = hp.material as ShaderMaterial
	_hp_label = hp.get_child(0) as Label
	var blood := _globe(bottom, Vector2(CENTER_W / 2.0 + GLOBE_GAP, -MARGIN - GLOBE), BLOOD_COLOR, "Blood")
	_blood_mat = blood.material as ShaderMaterial
	_blood_label = blood.get_child(0) as Label

	_sanity_label = _label(13, HORIZONTAL_ALIGNMENT_CENTER)
	_place(_sanity_label, bottom, Vector2(-CENTER_W / 2.0, -MARGIN - 98.0), Vector2(CENTER_W, 20.0))
	_sanity_fill = _bar(bottom, Vector2(-CENTER_W / 2.0, -MARGIN - 76.0), Vector2(CENTER_W, 12.0))
	for slot in abilities.loadout.size():
		var x := -SLOT_W - 4.0 if slot == 0 else 4.0
		var bg := _rect(Color(0.0, 0.0, 0.0, 0.7))
		_place(bg, bottom, Vector2(x, -MARGIN - 58.0), Vector2(SLOT_W, SLOT_H))
		var fill := ColorRect.new()
		fill.position = Vector2(2.0, 2.0)
		fill.size = Vector2(SLOT_W - 4.0, SLOT_H - 4.0)
		bg.add_child(fill)
		_slot_fills.append(fill)
		var def: Dictionary = abilities.slot_def(slot)
		var label := _label(13, HORIZONTAL_ALIGNMENT_LEFT)
		label.position = Vector2(8.0, 5.0)
		label.text = "%s   %s" % [KEYS[slot] if slot < KEYS.size() else "", str(def["name"])]
		bg.add_child(label)
		_slot_labels.append(label)
		var cost := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		cost.position = Vector2(SLOT_W - 48.0, 5.0)
		cost.size = Vector2(40.0, 20.0)
		cost.text = _cost_text(def)
		cost.modulate = Color(1.0, 0.6, 0.65)
		bg.add_child(cost)
		_slot_costs.append(cost)
	_dash_fill = _bar(bottom, Vector2(-SLOT_W - 4.0, -MARGIN - 20.0), Vector2(SLOT_W * 2.0 + 8.0, 6.0))
	_dash_fill.color = Color(0.45, 0.65, 1.0)


func set_health(current: float, maximum: float) -> void:
	set_health_fill(current / maxf(maximum, 0.01))
	set_health_text("%d / %d" % [int(current), int(maximum)])


## A hallucination's false health reading.
func set_health_fill(fraction: float) -> void:
	_hp_mat.set_shader_parameter("fill", clampf(fraction, 0.0, 1.0))


func set_health_text(text: String) -> void:
	_hp_label.text = text


## Per-frame update of everything but health.
func refresh(sanity_fraction: float, sanity_text: String, sanity_color: Color, dash_fraction: float) -> void:
	_sanity_fill.size.x = (CENTER_W - 4.0) * clampf(sanity_fraction, 0.0, 1.0)
	_sanity_fill.color = sanity_color
	_sanity_label.text = sanity_text
	_dash_fill.size.x = (SLOT_W * 2.0 + 6.0) * clampf(dash_fraction, 0.0, 1.0)
	var blood = _abilities.blood
	_blood_mat.set_shader_parameter("fill", blood.fraction())
	_blood_label.text = str(int(blood.value))
	for slot in _slot_fills.size():
		var charge: float = _abilities.ready_fraction(slot)
		var usable: bool = _abilities.can_use(slot)
		_slot_fills[slot].size.x = (SLOT_W - 4.0) * charge
		if usable:
			_slot_fills[slot].color = Color(0.5, 0.05, 0.12)
		elif charge >= 1.0:
			_slot_fills[slot].color = Color(0.2, 0.06, 0.09)  # off cooldown, not enough Blood
		else:
			_slot_fills[slot].color = Color(0.2, 0.2, 0.24)
		_slot_labels[slot].modulate.a = 1.0 if usable else 0.5
		var def: Dictionary = _abilities.slot_def(slot)
		var running: float = _abilities.thirst_left if str(def["kind"]) == "buff" else 0.0
		_slot_costs[slot].text = "%.1fs" % running if running > 0.0 else _cost_text(def)
		if running > 0.0:
			_slot_fills[slot].color = Color(0.75, 0.1, 0.15)  # the buff is running: the box glows


## Blood cost, or health for an ability paid in health (Blood Price).
static func _cost_text(def: Dictionary) -> String:
	return "%d HP" % int(def["health_cost"]) if def.has("health_cost") else str(int(def["cost"]))


# --------------------------------------------------------------- building ---
## A globe at `offset` from `anchor`, with a number (child 0) and a caption centred inside.
func _globe(anchor: Vector2, offset: Vector2, color: Color, caption: String) -> ColorRect:
	var globe := ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/globe.gdshader") as Shader
	mat.set_shader_parameter("liquid", color)
	globe.material = mat
	_place(globe, anchor, offset, Vector2(GLOBE, GLOBE))
	var value := _label(18, HORIZONTAL_ALIGNMENT_CENTER)
	value.position = Vector2(0.0, GLOBE / 2.0 - 16.0)
	value.size = Vector2(GLOBE, 24.0)
	globe.add_child(value)
	var cap := _label(11, HORIZONTAL_ALIGNMENT_CENTER)
	cap.text = caption.to_upper()
	cap.position = Vector2(0.0, GLOBE / 2.0 + 6.0)
	cap.size = Vector2(GLOBE, 16.0)
	cap.modulate = Color(1.0, 1.0, 1.0, 0.7)
	globe.add_child(cap)
	return globe


## A dark bar background with a fill inside; returns the fill.
func _bar(anchor: Vector2, offset: Vector2, bar_size: Vector2) -> ColorRect:
	var bg := _rect(Color(0.0, 0.0, 0.0, 0.7))
	_place(bg, anchor, offset, bar_size)
	var fill := ColorRect.new()
	fill.position = Vector2(2.0, 2.0)
	fill.size = bar_size - Vector2(4.0, 4.0)
	bg.add_child(fill)
	return fill


func _rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	return rect


func _label(font_size: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	return label


## Pins `control` to a screen anchor (0..1 on each axis) at a pixel offset, with a fixed size, and adds it.
func _place(control: Control, anchor: Vector2, offset: Vector2, control_size: Vector2) -> void:
	control.mouse_filter = MOUSE_FILTER_IGNORE
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = offset.x
	control.offset_top = offset.y
	control.offset_right = offset.x + control_size.x
	control.offset_bottom = offset.y + control_size.y
	add_child(control)
