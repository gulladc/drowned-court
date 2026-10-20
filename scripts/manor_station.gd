extends Node3D
## The centrepiece of one restorable Manor room (shelf, altar, tomb or training dummy) and the furnishing around it.
## It starts under a dust sheet, dim and grey; each restored tier warms its light, lights another candle and brightens
## the wood or stone.
## Placeholder 3D primitives for now (see docs/MANOR.md for the art plan).

const RUINED := Color(0.36, 0.34, 0.39)
const LIGHT_COLOR := Color(1.0, 0.72, 0.45)
const LIGHT_MIN := 0.12
const LIGHT_MAX := 2.0

var room_id := ""
var title := ""
var radius := 1.3  # how far the hero is kept away from its centre

var _max_tier := 1
var _tier := 0
var _parts: Array[Dictionary] = []  # {mat, restored: Color}
var _cover: MeshInstance3D
var _light: OmniLight3D
var _label: Label3D
var _flames: Array[MeshInstance3D] = []


func setup(def: Dictionary, tier: int, size := 1.0) -> void:
	room_id = str(def["id"])
	title = str(def["name"])
	_max_tier = (def["tiers"] as Array).size()
	scale = Vector3.ONE * size
	radius *= size
	var cover_size := Vector3(2.6, 1.2, 1.3)
	match str(def["kind"]):
		"shelf":
			cover_size = Vector3(3.4, 3.3, 1.0)
			_box(Vector3(3.0, 3.0, 0.7), Vector3(0.0, 1.5, 0.0), Color(0.4, 0.27, 0.16))
			for i in 3:
				var book := Color(0.55, 0.2, 0.2) if i == 1 else Color(0.25, 0.35, 0.5)
				_box(Vector3(2.6, 0.45, 0.2), Vector3(0.0, 0.7 + i * 0.85, 0.4), book)
		"altar":
			cover_size = Vector3(3.0, 3.0, 1.4)
			_box(Vector3(2.2, 0.9, 1.0), Vector3(0.0, 0.45, 0.0), Color(0.62, 0.6, 0.66))
			_box(Vector3(2.6, 2.4, 0.3), Vector3(0.0, 1.2, -0.7), Color(0.42, 0.4, 0.5))
			_box(Vector3(0.18, 1.5, 0.18), Vector3(0.0, 1.7, -0.45), Color(0.85, 0.75, 0.5))
			_box(Vector3(0.8, 0.18, 0.18), Vector3(0.0, 2.0, -0.45), Color(0.85, 0.75, 0.5))
		"tomb":
			cover_size = Vector3(3.0, 1.6, 1.6)
			_box(Vector3(2.4, 0.8, 1.1), Vector3(0.0, 0.4, 0.0), Color(0.5, 0.5, 0.56))
			var lid := _box(Vector3(2.6, 0.25, 1.25), Vector3(0.0, 0.92, 0.0), Color(0.62, 0.62, 0.68))
			lid.rotation_degrees.y = 7.0
		"yard":
			cover_size = Vector3(2.2, 2.7, 1.1)
			_dummy(Vector3.ZERO, 1.0)
	_dress(str(def["kind"]))
	_cover = MeshInstance3D.new()
	var sheet := BoxMesh.new()
	sheet.size = cover_size
	_cover.mesh = sheet
	var sheet_mat := StandardMaterial3D.new()
	sheet_mat.albedo_color = Color(0.6, 0.6, 0.68, 0.5)
	sheet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheet_mat.roughness = 1.0
	_cover.material_override = sheet_mat
	_cover.position = Vector3(0.0, cover_size.y / 2.0, 0.0)
	add_child(_cover)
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
	_label.position = Vector3(0.0, 2.7, 0.9)
	add_child(_label)
	for i in _max_tier:  # one candle per tier, lit as each tier is restored
		var flame := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.1
		ball.height = 0.2
		flame.mesh = ball
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color(1.0, 0.8, 0.45)
		flame.material_override = fm
		flame.position = Vector3(-0.5 + i * 0.5, 0.15, 1.0)
		add_child(flame)
		_flames.append(flame)
	set_tier(tier)


## The rest of the room: a rug and the furniture that says what the room was for.
func _dress(kind: String) -> void:
	match kind:
		"shelf":
			_box(Vector3(3.4, 0.04, 4.4), Vector3(0.0, 0.02, 2.4), Color(0.5, 0.15, 0.17))
			_box(Vector3(2.0, 0.12, 1.1), Vector3(0.0, 0.85, 2.6), Color(0.45, 0.3, 0.18))
			for x: float in [-1.8, 1.8]:
				_box(Vector3(0.12, 0.85, 1.0), Vector3(x * 0.5, 0.42, 2.6), Color(0.35, 0.23, 0.14))
			for x: float in [-3.6, 3.6]:
				_box(Vector3(0.7, 3.0, 3.6), Vector3(x, 1.5, 0.6), Color(0.4, 0.27, 0.16))
				_box(Vector3(0.2, 0.5, 3.0), Vector3(x - signf(x) * 0.4, 1.0, 0.6), Color(0.3, 0.38, 0.5))
		"altar":
			_box(Vector3(2.6, 0.04, 4.6), Vector3(0.0, 0.02, 2.6), Color(0.3, 0.2, 0.45))
			for z: float in [1.9, 3.1, 4.3]:
				for x: float in [-1.8, 1.8]:
					_box(Vector3(1.8, 0.5, 0.5), Vector3(x, 0.45, z), Color(0.4, 0.28, 0.2))
					_box(Vector3(1.8, 0.7, 0.12), Vector3(x, 0.9, z + 0.2), Color(0.4, 0.28, 0.2))
		"tomb":
			_box(Vector3(3.6, 0.04, 3.8), Vector3(0.0, 0.02, 2.2), Color(0.35, 0.37, 0.42))
			for x: float in [-3.6, 3.6]:
				_box(Vector3(2.2, 0.7, 1.0), Vector3(x, 0.35, 0.8), Color(0.5, 0.5, 0.56))
				var lid := _box(Vector3(2.4, 0.2, 1.15), Vector3(x, 0.8, 0.8), Color(0.62, 0.62, 0.68))
				lid.rotation_degrees.y = -5.0 * signf(x)
			for x: float in [-1.4, 1.4]:
				_box(Vector3(0.9, 0.9, 0.9), Vector3(x, 0.45, 3.4), Color(0.45, 0.45, 0.5))
		"yard":
			_box(Vector3(5.0, 0.04, 4.6), Vector3(0.0, 0.02, 2.2), Color(0.55, 0.46, 0.32))  # packed sand
			_dummy(Vector3(3.3, 0.0, 0.7), 0.8)
			_dummy(Vector3(4.3, 0.0, 2.6), 0.8)
			# the left side is kept clear for the Blood Basin (manor.gd)


func set_tier(tier: int) -> void:
	_tier = clampi(tier, 0, _max_tier)
	var t := float(_tier) / float(_max_tier)
	for part in _parts:
		(part["mat"] as StandardMaterial3D).albedo_color = RUINED.lerp(part["restored"] as Color, t)
	_cover.visible = _tier == 0
	_light.light_energy = lerpf(LIGHT_MIN, LIGHT_MAX, t)
	for i in _flames.size():
		_flames[i].visible = i < _tier
	var status := "ruined" if _tier == 0 else ("restored" if _tier == _max_tier else "tier %d of %d" % [_tier, _max_tier])
	_label.text = "%s\n%s" % [title.to_upper(), status]
	_label.modulate = Color(0.75, 0.75, 0.8) if _tier == 0 else Color(1.0, 0.88, 0.6)


## A straw training dummy: a post, a crossbar for arms and a sacking head.
func _dummy(at: Vector3, size: float) -> void:
	_box(Vector3(0.22, 2.0, 0.22) * size, at + Vector3(0.0, 1.0, 0.0) * size, Color(0.45, 0.3, 0.18))
	_box(Vector3(0.7, 1.0, 0.45) * size, at + Vector3(0.0, 1.35, 0.0) * size, Color(0.78, 0.64, 0.34))
	_box(Vector3(1.7, 0.18, 0.18) * size, at + Vector3(0.0, 1.65, 0.0) * size, Color(0.45, 0.3, 0.18))
	_box(Vector3(0.48, 0.5, 0.45) * size, at + Vector3(0.0, 2.1, 0.0) * size, Color(0.7, 0.6, 0.45))


func _box(size: Vector3, at: Vector3, restored: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.9
	node.material_override = mat
	node.position = at
	add_child(node)
	_parts.append({"mat": mat, "restored": restored})
	return node
