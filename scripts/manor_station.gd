extends Node3D
## The centrepiece of one restorable Manor room (shelf, altar, tomb or training dummy) and the furnishing around it,
## laid out by data/manor_dressing.json with the PixelLab art in assets/props/manor and assets/decals/manor.
## It is drawn ruined (dust sheet, broken) until the first tier is restored; each tier warms its light, lights another
## candle and brings the room's colour back.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const DRESSING := "res://data/manor_dressing.json"
const PROPS := "res://assets/props/manor/%s.png"
const DECALS := "res://assets/decals/manor/%s.png"
const LightProps := preload("res://scripts/light_props.gd")
const TIER_CANDLE := "candle_stick"  # unlit until its tier is restored
const RUINED := Color(0.8, 0.78, 0.86)  # how grey a ruined room is drawn
const LIGHT_COLOR := Color(1.0, 0.72, 0.45)
const LIGHT_MIN := 0.5
const LIGHT_MAX := 2.0

var room_id := ""
var title := ""
var radius := 1.3  # how far the hero is kept away from its centre

var _max_tier := 1
var _tier := 0
var _parts: Array[Dictionary] = []  # {sprite, ruined: Texture2D or null, restored: Texture2D or null}
var _light: OmniLight3D
var _label: Label3D
var _flames: Array[Node3D] = []
var _wicks: Array[Node3D] = []  # the same candles unlit


func setup(def: Dictionary, tier: int, size := 1.0) -> void:
	room_id = str(def["id"])
	title = str(def["name"])
	_max_tier = (def["tiers"] as Array).size()
	scale = Vector3.ONE * size
	var dressing: Dictionary = SpriteFactory.load_json(DRESSING).get(str(def["kind"]), {})
	radius = float(dressing.get("radius", radius)) * size
	var centre: Dictionary = dressing.get("centre", {})
	if not centre.is_empty():
		var states: bool = centre.get("states", true)  # false: one look, greyed while ruined (placeholder art)
		_add_piece({"art": centre["art"], "scale": centre.get("scale", 1.0), "states": states, "at": [0.0, 0.0]})
	for piece: Dictionary in dressing.get("props", []):
		_add_piece(piece)
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 2.3, 1.4)
	_light.light_color = LIGHT_COLOR
	_light.omni_range = 5.5
	add_child(_light)
	_label = Label3D.new()
	_label.font_size = 40
	_label.pixel_size = 0.01
	_label.outline_size = 12
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, 3.4, 0.6)
	add_child(_label)
	for i in _max_tier:  # one candle per tier, lit as each tier is restored
		for lit: bool in [true, false]:
			var candle := LightProps.make(TIER_CANDLE, lit)
			candle.scale = Vector3.ONE * 0.6
			candle.position = Vector3(-0.5 + i * 0.5, 0.0, 1.0)
			add_child(candle)
			(_flames if lit else _wicks).append(candle)
	set_tier(tier)


func set_tier(tier: int) -> void:
	_tier = clampi(tier, 0, _max_tier)
	var t := float(_tier) / float(_max_tier)
	for part in _parts:
		var sprite: Sprite3D = part["sprite"]
		sprite.modulate = RUINED.lerp(Color.WHITE, t)
		if part["ruined"] != null:
			sprite.texture = part["ruined"] if _tier == 0 else part["restored"]
	_light.light_energy = lerpf(LIGHT_MIN, LIGHT_MAX, t)
	for i in _flames.size():
		_flames[i].visible = i < _tier
		_wicks[i].visible = i >= _tier
	var status := "ruined" if _tier == 0 else ("restored" if _tier == _max_tier else "tier %d of %d" % [_tier, _max_tier])
	_label.text = "%s\n%s" % [title.to_upper(), status]
	_label.modulate = Color(0.75, 0.75, 0.8) if _tier == 0 else Color(1.0, 0.88, 0.6)


## One piece of the room from its dressing entry: upright or flat, one look or a ruined and a restored one.
func _add_piece(piece: Dictionary) -> void:
	var art := str(piece["art"])
	var at: Array = piece.get("at", [0.0, 0.0])
	var size := float(piece.get("scale", 1.0))
	var ruined: Texture2D = null
	var restored: Texture2D = null
	var tex: Texture2D
	if bool(piece.get("states", false)):
		ruined = load(PROPS % (art + "_ruined")) as Texture2D
		restored = load(PROPS % (art + "_restored")) as Texture2D
		tex = ruined
	var sprite: Sprite3D
	if bool(piece.get("flat", false)):
		sprite = SpriteFactory.flat(load(DECALS % art) as Texture2D, size, float(piece.get("lift", 0.01)))
		sprite.position += Vector3(float(at[0]), 0.0, float(at[1]))
		add_child(sprite)
	else:
		if tex == null:
			tex = load(PROPS % art) as Texture2D
		var root := SpriteFactory.upright(tex, size)
		root.position = Vector3(float(at[0]), 0.0, float(at[1]))
		add_child(root)
		sprite = root.get_child(0).get_child(0) as Sprite3D
	sprite.flip_h = bool(piece.get("flip", false))
	_parts.append({"sprite": sprite, "ruined": ruined, "restored": restored})
