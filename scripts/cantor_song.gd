extends Node3D
## The Drowned Cantor's maddening song, a component attached to the enemy (data: its "channel" block).
##
## It sings from the moment it can sense the hero: the first pulse lands after `windup` seconds, then one every
## `interval` seconds, each costing
## sanity no matter where the hero stands (cover does nothing). Pulses ramp up (`pulses`, the last one repeats), so
## killing it quickly costs little and ignoring it gets ugly. A shrinking ring on the floor counts down to each pulse.
## Dealing `interrupt_damage` within one interval breaks the song for `silence` seconds, and it starts over, small.

enum Phase { IDLE, WINDUP, SINGING, SILENCED }

const EnemyActor := preload("res://scripts/enemy.gd")

static var _ring_tex: GradientTexture2D

var _world: Node3D
var _enemy: Node3D
var _target: Node3D
var _cfg: Dictionary = {}
var _phase := Phase.IDLE
var _t := 0.0
var _pulse_i := 0
var _hurt := 0.0
var _color := Color(0.85, 0.45, 1.0)
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D


func configure(p_world: Node3D, p_enemy: Node3D, p_target: Node3D, p_cfg: Dictionary) -> void:
	_world = p_world
	_enemy = p_enemy
	_target = p_target
	_cfg = p_cfg
	var c: Array = p_cfg.get("color", [0.85, 0.45, 1.0])
	_color = Color(float(c[0]), float(c[1]), float(c[2]))


func _ready() -> void:
	_ring_mat = _make_ring_material()
	_ring = _make_ring(_ring_mat)
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.position.y = 1.2
	_light.light_color = _color
	_light.light_energy = 0.0
	_light.omni_range = 5.0
	add_child(_light)
	_ring.visible = false


func _process(delta: float) -> void:
	if _enemy.state == EnemyActor.State.DEAD:
		queue_free()
		return
	var off: Vector3 = _target.global_position - _enemy.global_position
	match _phase:
		Phase.IDLE:
			if Vector2(off.x, off.z).length() <= float(_cfg.get("range", 40.0)):
				_begin_windup()
		Phase.WINDUP:
			_t += delta
			_show_countdown(_t / float(_cfg["windup"]))
			if _t >= float(_cfg["windup"]):
				_pulse()  # the wind-up is the first countdown: the ring closes once and this pulse lands with it
		Phase.SINGING:
			_t += delta
			_show_countdown(_t / float(_cfg["interval"]))
			if _t >= float(_cfg["interval"]):
				_pulse()
		Phase.SILENCED:
			_t += delta
			if _t >= float(_cfg["silence"]):
				_begin_windup()


## The world reports every hit the hero lands on this enemy. Enough damage inside one interval breaks the song.
func note_damage(amount: float) -> void:
	if _phase != Phase.WINDUP and _phase != Phase.SINGING:
		return
	_hurt += amount
	if _hurt >= float(_cfg["interrupt_damage"]):
		_interrupt()


func _begin_windup() -> void:
	_phase = Phase.WINDUP
	_t = 0.0
	_hurt = 0.0
	_ring.visible = true
	_enemy.anim_override = &"sing"


func _pulse() -> void:
	var pulses: Array = _cfg["pulses"]
	var dmg := float(pulses[mini(_pulse_i, pulses.size() - 1)])
	_pulse_i += 1
	_phase = Phase.SINGING
	_t = 0.0
	_hurt = 0.0
	_world.director.on_song_pulse(dmg)
	_wave()


func _interrupt() -> void:
	_phase = Phase.SILENCED
	_t = 0.0
	_pulse_i = 0  # the song restarts from its quietest pulse
	_enemy.anim_override = &""
	_hurt = 0.0
	_ring.visible = false
	_light.light_energy = 0.0
	_world.director.on_song_interrupted()


## The countdown: a ring closing in on the Cantor, brighter as the pulse nears.
func _show_countdown(frac: float) -> void:
	var f := clampf(frac, 0.0, 1.0)
	_ring.scale = Vector3.ONE * lerpf(3.2, 1.0, f)
	_ring_mat.albedo_color = Color(_color.r * 1.5, _color.g * 1.5, _color.b * 1.5, lerpf(0.2, 0.95, f))
	_light.light_energy = lerpf(0.6, 3.0, f)
	_world.director.note_song_pressure(f)


## The pulse itself: a bright ring racing outward across the whole floor.
func _wave() -> void:
	var wave_mat := _make_ring_material()
	wave_mat.albedo_color = Color(_color.r * 2.0, _color.g * 2.0, _color.b * 2.0, 1.0)
	var wave := _make_ring(wave_mat)
	add_child(wave)
	var tween := wave.create_tween()
	tween.set_parallel(true)
	tween.tween_property(wave, "scale", Vector3.ONE * 24.0, 0.6)
	tween.tween_property(wave_mat, "albedo_color:a", 0.0, 0.6)
	tween.chain().tween_callback(wave.queue_free)
	_light.light_energy = 8.0


func _make_ring(mat: StandardMaterial3D) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 2.0
	mesh.orientation = PlaneMesh.FACE_Y
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06
	return ring


func _make_ring_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _texture()
	return mat


static func _texture() -> GradientTexture2D:
	if _ring_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.7, 0.86, 0.96, 1.0])
		grad.colors = PackedColorArray([
			Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)])
		_ring_tex = GradientTexture2D.new()
		_ring_tex.gradient = grad
		_ring_tex.fill = GradientTexture2D.FILL_RADIAL
		_ring_tex.fill_from = Vector2(0.5, 0.5)
		_ring_tex.fill_to = Vector2(1.0, 0.5)
		_ring_tex.width = 128
		_ring_tex.height = 128
	return _ring_tex
