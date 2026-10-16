extends Node3D
## A rune seal on the floor that detonates after a delay: the boss's "avoid this spot" attack.
## Spawned by enemy.gd for attacks of type "seals". Fades in as a warning, then hits anything inside it.

const Sfx := preload("res://scripts/sfx.gd")
const SealPulse := preload("res://scripts/seal_pulse.gd")

var _world: Node3D
var _target: Node3D
var _radius := 1.6
var _delay := 1.5
var _damage := 20.0
var _knockback := 6.0
var _texture: Texture2D
var _t := 0.0
var _fired := false
var _quad: MeshInstance3D
var _mat: StandardMaterial3D


func configure(
	p_world: Node3D, p_target: Node3D, p_radius: float, p_delay: float, p_damage: float, p_knockback: float,
	p_texture: Texture2D
) -> void:
	_world = p_world
	_target = p_target
	_radius = p_radius
	_delay = p_delay
	_damage = p_damage
	_knockback = p_knockback
	_texture = p_texture


func _ready() -> void:
	add_to_group(&"hazards")
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * _radius * 2.0
	mesh.orientation = PlaneMesh.FACE_Y
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.albedo_texture = _texture
	_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.position.y = 0.03
	add_child(_quad)


func _process(delta: float) -> void:
	if _fired:
		return
	_t += delta
	var progress := clampf(_t / _delay, 0.0, 1.0)
	# Fades in quickly so it reads as soon as it appears, then brightens and spins faster toward the hit.
	var alpha := minf(_t / 0.3, 1.0) * lerpf(0.4, 0.85, progress)
	_mat.albedo_color.a = alpha
	_quad.rotation.y += delta * lerpf(0.8, 3.5, progress)
	if _t >= _delay:
		_detonate()


func _detonate() -> void:
	_fired = true
	Sfx.play(self, &"hit", -3.0)
	if _target != null and is_instance_valid(_target):
		var d := _target.global_position - global_position
		if Vector2(d.x, d.z).length() <= _radius * 0.9:
			if _target.take_damage(_damage, global_position, _knockback):
				_world.on_player_hurt(_damage)
	_pulse()


## The detonation: the shared green flash (seal_pulse.gd), plus the seal art itself flaring and fading.
func _pulse() -> void:
	SealPulse.play(get_parent(), global_position, _radius)
	_mat.albedo_color = Color(0.5, 1.6, 0.7, 1.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_quad, "scale", Vector3(1.2, 1.0, 1.2), 0.3)
	tween.tween_property(_mat, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(queue_free)


## Removes the seal without detonating it (the boss died).
func dismiss() -> void:
	if _fired:
		return
	_fired = true
	var tween := create_tween()
	tween.tween_property(_mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(queue_free)
