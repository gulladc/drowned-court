extends Node3D
## Blood Plague's clot: flies straight along the hero's aim and pierces, striking every enemy it passes through once
## for a little damage and infecting it (damage over time, see enemy.gd apply_plague). Pops on pillars, walls and at
## the end of its (short) range.
## Tuning: data/abilities.json ("blood_plague").

const EnemyActor := preload("res://scripts/enemy.gd")
const HEIGHT := 0.9

static var _tex: GradientTexture2D

var _world: Node3D
var _abilities: Node  # abilities.gd: resolves the hit
var _dir := Vector3.RIGHT
var _def: Dictionary
var _speed := 11.0
var _radius := 0.45
var _life := 1.0
var _dps := 0.0  # snapshot of the damage per second at cast, so a sanity change mid-flight does not alter it
var _struck: Array[Node3D] = []  # enemies this clot already passed through
var _dead := false
var _t := 0.0
var _quad: MeshInstance3D
var _mat: StandardMaterial3D
var _light: OmniLight3D


func configure(p_world: Node3D, p_abilities: Node, p_dir: Vector3, def: Dictionary) -> void:
	_world = p_world
	_abilities = p_abilities
	_dir = Vector3(p_dir.x, 0.0, p_dir.z).normalized()
	_def = def
	_speed = float(def["speed"])
	_radius = float(def["size"])
	_life = float(def["range"]) / maxf(_speed, 0.1)
	_dps = _abilities.damage(float(def["dot_dps"]))


func _ready() -> void:
	add_to_group(&"hero_shots")
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * _radius * 2.6
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.no_depth_test = true
	_mat.albedo_texture = _texture()
	_mat.albedo_color = Color(1.6, 0.12, 0.2, 0.95)
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.15, 0.2)
	_light.light_energy = 2.5
	_light.omni_range = 3.5
	add_child(_light)


func _process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	_life -= delta
	_quad.scale = Vector3.ONE * (1.0 + 0.15 * sin(_t * 22.0))
	global_position += _dir * _speed * delta
	global_position.y = HEIGHT
	if _life <= 0.0 or not _world.is_on_floor(global_position, -0.3):
		_pop()
		return
	for p: Vector3 in _world.pillars:
		if Vector2(global_position.x - p.x, global_position.z - p.z).length() < _world.PILLAR_RADIUS + _radius * 0.5:
			_pop()
			return
	for e: Node3D in _world.enemies.duplicate():  # a strike can kill, which removes the enemy from the list
		if e.state == EnemyActor.State.DEAD or _struck.has(e):
			continue
		var d := e.global_position - global_position
		if Vector2(d.x, d.z).length() < _radius + float(e.radius):
			_struck.append(e)
			_abilities.strike(e, float(_def["impact_damage"]), Vector2(_dir.x, _dir.z), 1.5)
			if e.state != EnemyActor.State.DEAD:
				e.apply_plague(_dps, float(_def["dot_seconds"]))


func _pop() -> void:
	_dead = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_quad, "scale", Vector3.ONE * 2.0, 0.2)
	tween.tween_property(_mat, "albedo_color:a", 0.0, 0.2)
	tween.tween_property(_light, "light_energy", 0.0, 0.2)
	tween.chain().tween_callback(queue_free)


static func _texture() -> GradientTexture2D:
	if _tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
		_tex = GradientTexture2D.new()
		_tex.gradient = grad
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(1.0, 0.5)
		_tex.width = 64
		_tex.height = 64
	return _tex
