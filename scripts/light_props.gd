extends RefCounted
## Candles and wall sconces: the art in assets/props/lights (cut from raw/manor by tools/make_manor_assets.py, which
## finds each flame by its colour) at the sizes and odds in data/light_props.json. The body is a shaded sprite, so it
## sits in the room's light; the flames are an unshaded copy of just the flame pixels, so they glow. Without that art
## everything falls back to the old plain candle.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const DIR := "res://assets/props/lights/%s"
const DATA := "res://data/light_props.json"
const OLD_CANDLE := "res://assets/props/candle.png"

static var _meta := {}
static var _data := {}


static func _load() -> void:
	if _data.is_empty():
		_data = SpriteFactory.load_json(DATA)
		if ResourceLoader.exists(DIR % "lights.json"):
			_meta = SpriteFactory.load_json(DIR % "lights.json")


## A random light of `kind` ("candle" or "sconce"), only ones that fit on a pit's lip if `small`; "" if there is none.
static func pick(kind: String, rng: RandomNumberGenerator, small := false) -> String:
	_load()
	var names: Array[String] = []
	var weights: Array[float] = []
	for id: String in _meta:
		var d: Dictionary = _data.get(id, {})
		if str(_meta[id]["kind"]) == kind and (not small or bool(d.get("small", false))):
			names.append(id)
			weights.append(float(d.get("weight", 1.0)))
	if names.is_empty():
		return ""
	return names[rng.rand_weighted(PackedFloat32Array(weights))]


static func sconce_mount() -> float:
	_load()
	return float(_data.get("sconce_mount", 2.1))


## The light `id` (lit, or its unlit art when it has one), as a node whose origin is its foot on the floor (a candle,
## leaning back like every upright sprite) or the middle of its back on the wall (a sconce, flat on the wall). Its
## meta "flame" is where its flames are, in its own space, and "energy" how strong a light to give it. "" builds the
## old plain candle.
static func make(id: String, lit := true) -> Node3D:
	_load()
	if id == "" or not _meta.has(id):
		var old := load(OLD_CANDLE) as Texture2D
		var s := Sprite3D.new()
		s.texture = old
		var root := SpriteFactory.stand_sprite(s, old.get_height(), false)  # unshaded: the flame must look lit
		root.set_meta("flame", Vector3(0.0, 0.95, 0.0))
		root.set_meta("energy", 1.0)
		return root
	var m: Dictionary = _meta[id]
	var w := float(m["w"])
	var h := float(m["h"])
	var d: Dictionary = _data.get(id, {})
	var px := float(d.get("height", 1.0)) / h  # metres per pixel
	var unlit := not lit and bool(m["unlit"])
	var body := _sprite(load(DIR % ("%s%s.png" % [id, "_unlit" if unlit else ""])) as Texture2D, px, true)
	var shade := float(d.get("shade", 1.0))
	body.modulate = Color(shade, shade, shade)
	var root: Node3D
	var holder: Node3D
	if str(m["kind"]) == "sconce":
		root = Node3D.new()
		holder = root
		body.position = Vector3(0.0, 0.0, 0.03)
		root.add_child(body)
	else:
		root = SpriteFactory.stand_sprite(body, int(h), true)
		body.pixel_size = px
		body.position.y = h * px / 2.0
		holder = body.get_parent()
	var centre := Vector2.ZERO
	for f: Array in m["flames"]:
		centre += Vector2(float(f[0]), float(f[1])) / float((m["flames"] as Array).size())
	var at := body.position + Vector3((centre.x - w / 2.0) * px, (h / 2.0 - centre.y) * px, 0.0)
	root.set_meta("flame", holder.transform * at if holder != root else at)
	root.set_meta("energy", float(d.get("energy", 1.0)))
	if lit:
		var flame := _sprite(load(DIR % ("%s_flame.png" % id)) as Texture2D, px, false)
		flame.position = body.position + Vector3(0.0, 0.0, 0.005)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(flame)
	return root


static func _sprite(tex: Texture2D, px: float, shaded: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = px
	s.shaded = shaded
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	return s
