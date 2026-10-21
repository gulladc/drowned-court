extends RefCounted
## The floor shape of a run room: its rectangle minus the cuts of one shape from data/room_shapes.json, picked at
## random per room entry and maybe mirrored east-west. A cut touching the north wall is solid masonry; any other cut
## is a flooded pit with a low stone lip. Walkers stay out of both; shots stop at masonry but fly over pits.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const WaterMirror := preload("res://scripts/water_mirror.gd")
const STILL_WATER := preload("res://assets/shaders/still_water.gdshader")

const SHAPES_PATH := "res://data/room_shapes.json"
const LIP_HEIGHT := 0.35
const LIP_WIDTH := 0.3
const WATER_LEVEL := 0.03

var size := Vector2(16.0, 12.0)
var id := "hall"
var cuts: Array[Rect2] = []  # on the floor: x is world x, y is world z
var solid: Array[bool] = []  # true = masonry (touches the north wall), false = a pit

var _all: Dictionary = {}


## Picks one of the room's "shapes" (or `force` when it names one) for a room of `room_size`.
func choose(room: Dictionary, room_size: Vector2, rng: RandomNumberGenerator, force := "") -> void:
	if _all.is_empty():
		_all = SpriteFactory.load_json(SHAPES_PATH)
	var options: Array = room.get("shapes", ["hall"])
	var pick := force if _all.has(force) else str(options[rng.randi() % options.size()])
	setup(room_size, _all[pick], rng.randf() < 0.5)
	id = pick


func setup(room_size: Vector2, fractions: Array, mirror: bool) -> void:
	size = room_size
	cuts.clear()
	solid.clear()
	for f: Array in fractions:
		var x0 := float(f[0])
		var x1 := float(f[2])
		if mirror:
			var t := x0
			x0 = 1.0 - x1
			x1 = 1.0 - t
		var z0 := float(f[1])
		var z1 := float(f[3])
		cuts.append(Rect2(-size.x / 2.0 + x0 * size.x, -size.y / 2.0 + z0 * size.y, (x1 - x0) * size.x, (z1 - z0) * size.y))
		solid.append(z0 <= 0.001)


## True when `pos` is on the floor at least `margin` m from the walls and the cuts. A negative margin is a check for
## something in the air (a shot): it passes over pits and only masonry and the outer walls stop it.
func contains(pos: Vector3, margin: float) -> bool:
	if absf(pos.x) > size.x / 2.0 - margin or absf(pos.z) > size.y / 2.0 - margin:
		return false
	var p := Vector2(pos.x, pos.z)
	for i in cuts.size():
		if (solid[i] or margin >= 0.0) and cuts[i].grow(margin).has_point(p):
			return false
	return true


## The z of the north wall's face at `x`: the outer wall, or the south face of masonry cut out there; INF when `x` is
## within `clear` m of a masonry block's side (no flat wall for a sconce).
func north_face(x: float, clear: float) -> float:
	var z := -size.y / 2.0
	for i in cuts.size():
		if not solid[i]:
			continue
		var r := cuts[i]
		if x > r.position.x - clear and x < r.end.x + clear:
			if x < r.position.x + clear or x > r.end.x - clear:
				return INF
			z = maxf(z, r.end.y)
	return z


func random_point(margin: float) -> Vector3:
	for attempt in 60:
		var p := Vector3(
			randf_range(-size.x / 2.0 + margin, size.x / 2.0 - margin), 0.0,
			randf_range(-size.y / 2.0 + margin, size.y / 2.0 - margin))
		if contains(p, margin):
			return p
	return nearest(Vector3.ZERO, margin)


## The closest spot to `pos` that is on the floor `margin` m clear (searched in rings), or `pos` if none is.
func nearest(pos: Vector3, margin: float) -> Vector3:
	if contains(pos, margin):
		return pos
	for ring in range(1, 30):
		for step in 16:
			var p := pos + Vector3.RIGHT.rotated(Vector3.UP, TAU * float(step) / 16.0) * 0.5 * float(ring)
			if contains(p, margin):
				return p
	return pos


## Pushes a walker of `radius` at `pos` out of the cuts. Given where it came `from`, one walking straight into a cut
## also slides along it toward its nearer open end, so chasers find their way around pits instead of sticking.
func push_out(pos: Vector3, radius: float, from := Vector3.INF) -> Vector3:
	var p := Vector2(pos.x, pos.z)
	for i in cuts.size():
		var r := cuts[i].grow(radius)
		if not r.has_point(p):
			continue
		var left := p.x - r.position.x
		var right := r.end.x - p.x
		var top := p.y - r.position.y
		var bottom := r.end.y - p.y
		var depth := minf(minf(left, right), minf(top, bottom))
		var move := Vector2(pos.x - from.x, pos.z - from.z) if from.is_finite() else Vector2.ZERO
		if depth == left or depth == right:
			p.x = r.position.x if depth == left else r.end.x
			if absf(move.y) < absf(move.x) * 0.5:
				p.y += depth * _open_end(top < bottom, cuts[i].position.y, cuts[i].end.y, size.y)
		else:
			p.y = r.position.y if depth == top else r.end.y
			if absf(move.x) < absf(move.y) * 0.5:
				p.x += depth * _open_end(left < right, cuts[i].position.x, cuts[i].end.x, size.x)
	return Vector3(p.x, pos.y, p.y)


## -1 or +1: which way along a cut's side to slide, toward the nearer end unless that end is against an outer wall.
static func _open_end(nearer_low: bool, low: float, high: float, span: float) -> float:
	if low <= -span / 2.0 + 0.01:
		return 1.0
	if high >= span / 2.0 - 0.01:
		return -1.0
	return -1.0 if nearer_low else 1.0


## Builds the masonry blocks and the pits under `root`; returns spots for candles on the pits' lips.
func build(root: Node3D, wall_mat: Material, wall_height: float) -> Array[Vector3]:
	var candles: Array[Vector3] = []
	var water: ShaderMaterial = null
	if solid.has(false):  # one mirror for all the room's pits: they lie at the same height
		var mirror := WaterMirror.new()
		mirror.level = WATER_LEVEL
		root.add_child(mirror)
		water = ShaderMaterial.new()
		water.shader = STILL_WATER
		water.set_shader_parameter("reflection", mirror.texture())
	for i in cuts.size():
		var r := cuts[i]
		var centre := Vector3(r.get_center().x, 0.0, r.get_center().y)
		if solid[i]:
			_box(root, Vector3(r.size.x, wall_height, r.size.y), centre + Vector3(0.0, wall_height / 2.0, 0.0), wall_mat)
			continue
		var plane := PlaneMesh.new()
		plane.size = r.size
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.material_override = water
		node.position = centre + Vector3(0.0, WATER_LEVEL, 0.0)
		root.add_child(node)
		var half := r.size / 2.0
		var lip := LIP_WIDTH / 2.0
		var h := LIP_HEIGHT / 2.0
		var west := r.position.x > -size.x / 2.0 + 0.01  # false: this side is against an outer wall
		var east := r.end.x < size.x / 2.0 - 0.01
		if r.position.y > -size.y / 2.0 + 0.01:
			_box(root, Vector3(r.size.x, LIP_HEIGHT, LIP_WIDTH), centre + Vector3(0.0, h, -half.y + lip), wall_mat)
			if west:
				candles.append(Vector3(r.position.x + 0.3, LIP_HEIGHT, r.position.y + 0.2))
			if east:
				candles.append(Vector3(r.end.x - 0.3, LIP_HEIGHT, r.position.y + 0.2))
		if r.end.y < size.y / 2.0 - 0.01:
			_box(root, Vector3(r.size.x, LIP_HEIGHT, LIP_WIDTH), centre + Vector3(0.0, h, half.y - lip), wall_mat)
		if west:
			_box(root, Vector3(LIP_WIDTH, LIP_HEIGHT, r.size.y), centre + Vector3(-half.x + lip, h, 0.0), wall_mat)
		if east:
			_box(root, Vector3(LIP_WIDTH, LIP_HEIGHT, r.size.y), centre + Vector3(half.x - lip, h, 0.0), wall_mat)
	return candles


static func _box(root: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = box_size
	var node := MeshInstance3D.new()
	node.mesh = box
	node.material_override = mat
	node.position = pos
	root.add_child(node)
