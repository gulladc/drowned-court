extends Node3D
## The visual for one Witness stare: a ground ribbon from the Witness to the target (dashed while the aim can still
## change, solid once locked), an aerial ribbon for line-of-sight beams, and a contracting ring around the hero.
## Shaders: assets/shaders/gaze_line.gdshader and gaze_ring.gdshader. Driven each frame by the SanityDirector.

const LINE_SHADER := "res://assets/shaders/gaze_line.gdshader"
const RING_SHADER := "res://assets/shaders/gaze_ring.gdshader"
const FLOOR_Y := 0.09

var width_min := -1.0  # override the ribbon's width range (metres); negative keeps the built-in widths
var width_max := -1.0
var soft := false  # wide lanes (Hollow Self): stay violet and see-through once locked instead of white-hot

var _floor: MeshInstance3D
var _air: MeshInstance3D
var _ring: MeshInstance3D
var _projectile := false


## `projectile` true draws only a dashed ground aim line (the orb's path); false adds the aerial beam and the ring.
func setup(color: Color, projectile: bool) -> void:
	_projectile = projectile
	_floor = _make_ribbon(color, projectile)
	if soft:
		var fm := _floor.material_override as ShaderMaterial
		fm.set_shader_parameter("lock_white", 0.2)
		fm.set_shader_parameter("lock_alpha", 0.5)
	if not projectile:
		_air = _make_ribbon(color, false)
		_ring = _make_ring(color)


## `from`/`to` are the line's ends in world space (the ground line is projected onto the floor). `frac` is the
## stare's charge, 0..1; `locked` is true once the aim can no longer change. `hero_pos` is where the ring goes.
func update_line(from: Vector3, to: Vector3, frac: float, locked: bool, hero_pos: Vector3) -> void:
	visible = true
	var width := lerpf(0.3, 0.55, frac) if _projectile else lerpf(0.45, 0.8, frac)
	if width_min >= 0.0:
		width = lerpf(width_min, width_max, frac)
	_place(_floor, Vector3(from.x, FLOOR_Y, from.z), Vector3(to.x, FLOOR_Y, to.z), width, frac, locked, true)
	if _air != null:
		_place(_air, from, to, 0.35, frac, locked, false)
	if _ring != null:
		_ring.global_position = Vector3(hero_pos.x, FLOOR_Y + 0.01, hero_pos.z)
		var mat := _ring.material_override as ShaderMaterial
		mat.set_shader_parameter("charge", frac)
		mat.set_shader_parameter("locked", 1.0 if locked else 0.0)


func _place(
	node: MeshInstance3D, from: Vector3, to: Vector3, width: float, frac: float, locked: bool, flat: bool
) -> void:
	var delta := to - from
	var length := maxf(delta.length(), 0.1)
	var d := delta / length
	var across: Vector3
	var normal: Vector3
	if flat:
		across = d.cross(Vector3.UP).normalized()
		normal = Vector3.UP
	else:
		# Stand the ribbon up so it faces the tilted camera: its width runs along the part of UP that is not along d.
		across = (Vector3.UP - d * d.dot(Vector3.UP)).normalized()
		normal = across.cross(d)
	(node.mesh as QuadMesh).size = Vector2(width, length)
	node.global_transform = Transform3D(Basis(across, d, normal), (from + to) * 0.5)
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("half_width", width * 0.5)
	mat.set_shader_parameter("line_length", length)
	mat.set_shader_parameter("charge", frac)
	mat.set_shader_parameter("locked", 1.0 if locked else 0.0)


func _make_ribbon(color: Color, dashed: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load(LINE_SHADER) as Shader
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("dashed", 1.0 if dashed else 0.0)
	mat.render_priority = 5
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _make_ring(color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3.2, 3.2)
	node.mesh = quad
	node.rotation_degrees = Vector3(-90.0, 0.0, 0.0)  # lay the quad flat
	var mat := ShaderMaterial.new()
	mat.shader = load(RING_SHADER) as Shader
	mat.set_shader_parameter("tint", color)
	mat.render_priority = 6
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
