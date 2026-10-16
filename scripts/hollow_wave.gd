extends Node3D
## The Hollow Self's crescent wave: a flat, violet slash that skims across the floor along the line it was aimed on.
## Dodgeable (slow enough to sidestep, and the dash's invulnerability carries the hero through it). Pops on pillars
## and walls. Art: assets/vfx/hollow_crescent.png (Pixel Lab, strip + JSON from tools/make_vfx_strip.py).

const SpriteFactoryLoader := preload("res://scripts/sprite_factory.gd")
const PlayerActor := preload("res://scripts/player.gd")
const HollowMoves := preload("res://scripts/hollow_moves.gd")

const ART := "res://assets/vfx/hollow_crescent"
const ART_SIZE := 2.1  # metres across the whole frame
const TRAIL_GAP := 0.4  # metres between tracer ghosts

static var _meta: Dictionary

var _world: Node3D
var _target: Node3D
var _dir := Vector3.FORWARD
var _speed := 8.0
var _radius := 0.85
var _damage := 18.0
var _knockback := 5.0
var _life := 1.6
var _color := Color(0.62, 0.38, 1.0)
var _from := Vector3.ZERO
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _quad: QuadMesh
var _mesh: MeshInstance3D
var _dead := false
var _age := 0.0
var _frames := 1
var _trail_acc := 0.0


func configure(p_world: Node3D, p_target: Node3D, p_dir: Vector3, cfg: Dictionary, p_color: Color) -> void:
	_world = p_world
	_target = p_target
	_dir = Vector3(p_dir.x, 0.0, p_dir.z).normalized()
	_speed = float(cfg.get("speed", 8.0))
	_radius = float(cfg.get("wave_radius", 0.85))
	_damage = float(cfg["damage"]) * float(_world.mods["enemy_damage"])
	_knockback = float(cfg.get("knockback", 5.0))
	_life = float(cfg.get("lifetime", 1.6))
	_color = p_color


func _ready() -> void:
	add_to_group(&"hazards")
	var quad := QuadMesh.new()
	quad.size = Vector2(ART_SIZE, ART_SIZE)
	quad.orientation = PlaneMesh.FACE_Y
	_quad = quad
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.albedo_texture = load(ART + ".png") as Texture2D
	_frames = int(_art()["frames"])
	_mat.uv1_scale = Vector3(-1.0 / _frames, 1.0, 1.0)  # mirrored: the art is a C, the wave flies as a D (bulge first)
	_mat.albedo_color = Color(_color.r * 1.6, _color.g * 1.6, _color.b * 1.6, 0.95)
	var mesh := MeshInstance3D.new()
	_mesh = mesh
	mesh.mesh = quad
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The texture is mirrored, so its curved edge faces +X, the way it travels.
	mesh.rotation.y = atan2(-_dir.z, _dir.x)
	mesh.position.y = 0.12
	add_child(mesh)
	_light = OmniLight3D.new()
	_light.light_color = _color
	_light.light_energy = 2.2
	_light.omni_range = 3.5
	_light.position.y = 0.6
	add_child(_light)
	_from = global_position


func dismiss() -> void:
	if not _dead:
		_pop()


func _process(delta: float) -> void:
	if _dead:
		return
	_life -= delta
	_age += delta
	_mat.uv1_offset.x = float(int(_age * float(_art()["fps"])) % _frames + 1) / float(_frames)
	var before := global_position
	global_position += _dir * _speed * delta
	_trail_acc += _speed * delta
	while _trail_acc >= TRAIL_GAP:
		_trail_acc -= TRAIL_GAP
		_leave_ghost(-_dir * _trail_acc)
	if _life <= 0.0 or not _world.is_on_floor(global_position, -0.3):
		_pop()
		return
	for p: Vector3 in _world.pillars:
		if Vector2(global_position.x - p.x, global_position.z - p.z).length() < _world.PILLAR_RADIUS + _radius * 0.5:
			_pop()
			return
	if _target.state == PlayerActor.State.DASH:
		return  # the dash's brief invulnerability carries the hero through
	if HollowMoves.segment_hits(before, global_position, _target.global_position, _radius + float(_target.radius)):
		if _target.take_damage(_damage, global_position - _dir, _knockback):
			_world.on_player_hurt(_damage)
		_pop()


## A fading, shrinking copy left behind: the wave's tracer (its trailing sparks).
func _leave_ghost(shift: Vector3) -> void:
	var ghost := MeshInstance3D.new()
	ghost.mesh = _quad
	var gm := _mat.duplicate() as StandardMaterial3D
	gm.albedo_color = Color(_color.r * 1.3, _color.g * 1.3, _color.b * 1.3, 0.4)
	ghost.material_override = gm
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(ghost)
	ghost.global_position = global_position + shift + Vector3(0.0, 0.1, 0.0)
	ghost.rotation.y = _mesh.rotation.y
	var tween := ghost.create_tween()
	tween.set_parallel(true)
	tween.tween_property(gm, "albedo_color:a", 0.0, 0.3)
	tween.tween_property(ghost, "scale", Vector3(0.7, 0.7, 0.7), 0.3)
	tween.chain().tween_callback(ghost.queue_free)


func _pop() -> void:
	_dead = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_mat, "albedo_color:a", 0.0, 0.2)
	tween.tween_property(_light, "light_energy", 0.0, 0.2)
	tween.chain().tween_callback(queue_free)


static func _art() -> Dictionary:
	if _meta.is_empty():
		_meta = SpriteFactoryLoader.load_json(ART + ".json")
	return _meta
