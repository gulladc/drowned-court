extends Node3D
## The Pale Watcher's charged stare: a slow green orb fired along the line it aimed. It steers a little toward
## the hero for a short time (`turn`, `home_time`), then flies straight. It pops on pillars and walls, and costs
## sanity when it touches the hero. Dashing carries the hero through it.

const PlayerActor := preload("res://scripts/player.gd")
const HEIGHT := 1.0

static var _tex: GradientTexture2D

var _world: Node3D
var _target: Node3D
var _dir := Vector3.FORWARD
var _speed := 6.5
var _radius := 0.5
var _burst := 9.0
var _life := 3.0
var _color := Color(0.45, 0.95, 0.7)
var _turn := 0.0  # homing: radians per second the orb may steer toward the hero
var _home_time := 0.0  # for this many seconds after launch, then it flies straight
var _dead := false
var _t := 0.0
var _quad: MeshInstance3D
var _mat: StandardMaterial3D
var _light: OmniLight3D


func configure(
	p_world: Node3D, p_target: Node3D, p_dir: Vector3, p_speed: float, p_radius: float, p_burst: float,
	p_life: float, p_color: Color, p_turn := 0.0, p_home_time := 0.0
) -> void:
	_world = p_world
	_target = p_target
	_dir = Vector3(p_dir.x, 0.0, p_dir.z).normalized()
	_speed = p_speed
	_radius = p_radius
	_burst = p_burst
	_life = p_life
	_color = p_color
	_turn = p_turn
	_home_time = p_home_time


func _ready() -> void:
	add_to_group(&"orbs")
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * _radius * 3.2
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.no_depth_test = true
	_mat.albedo_texture = _texture()
	_mat.albedo_color = Color(_color.r * 1.8, _color.g * 1.8, _color.b * 1.8, 0.95)
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	_light = OmniLight3D.new()
	_light.light_color = _color
	_light.light_energy = 3.0
	_light.omni_range = 4.0
	add_child(_light)
	position.y = HEIGHT


func _process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	_life -= delta
	_quad.scale = Vector3.ONE * (1.0 + 0.12 * sin(_t * 18.0))
	if _t < _home_time and _turn > 0.0:
		var want := _target.global_position - global_position
		want.y = 0.0
		if want.length() > 0.1:
			var off := _dir.signed_angle_to(want.normalized(), Vector3.UP)
			_dir = _dir.rotated(Vector3.UP, clampf(off, -_turn * delta, _turn * delta))
	global_position += _dir * _speed * delta
	global_position.y = HEIGHT
	if _life <= 0.0 or not _world.is_on_floor(global_position, -0.3):
		_pop()
		return
	for p: Vector3 in _world.pillars:
		if Vector2(global_position.x - p.x, global_position.z - p.z).length() < _world.PILLAR_RADIUS + _radius * 0.5:
			_pop()
			return
	var d := _target.global_position - global_position
	if Vector2(d.x, d.z).length() < _radius + float(_target.radius):
		if _target.state == PlayerActor.State.DASH:
			return  # the dash's brief invulnerability carries the hero through
		_world.director.on_sanity_orb_hit(_burst)
		_pop()


func _pop() -> void:
	_dead = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_quad, "scale", Vector3.ONE * 2.2, 0.25)
	tween.tween_property(_mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_property(_light, "light_energy", 0.0, 0.25)
	tween.chain().tween_callback(queue_free)


static func _texture() -> GradientTexture2D:
	if _tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
		_tex = GradientTexture2D.new()
		_tex.gradient = grad
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(1.0, 0.5)
		_tex.width = 64
		_tex.height = 64
	return _tex
