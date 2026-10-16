extends Node3D
## One of the Hollow Self's echoes: a translucent copy that appears around the hero, shows the line it will take
## (tracking the hero, then locking), and dashes down it. Damages the hero once if they are on the line.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const Afterimage := preload("res://scripts/afterimage.gd")
const GazeBeam := preload("res://scripts/gaze_beam.gd")
const HollowRing := preload("res://scripts/hollow_ring.gd")
const HollowMoves := preload("res://scripts/hollow_moves.gd")
const PlayerActor := preload("res://scripts/player.gd")
const Sfx := preload("res://scripts/sfx.gd")

var _world: Node3D
var _target: Node3D
var _cfg: Dictionary = {}
var _color := Color(0.62, 0.38, 1.0)
var _delay := 1.0
var _t := 0.0
var _aim := Vector3.FORWARD
var _locked := false
var _dashing := false
var _left := 0.0
var _hit_done := false
var _sprite: AnimatedSprite3D
var _beam: Node3D
var _trail_acc := 0.0
var _ring: Node3D


func configure(p_world: Node3D, p_target: Node3D, cfg: Dictionary, delay: float, color: Color, sheet: String) -> void:
	_world = p_world
	_target = p_target
	_cfg = cfg
	_delay = delay
	_color = color
	_sprite = SpriteFactory.make_animated(sheet)
	var root := SpriteFactory.stand_sprite(_sprite, int(_sprite.get_meta("frame_h")), false)
	root.scale = Vector3.ONE * float(cfg.get("echo_scale", 1.3))
	add_child(root)
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.modulate = Color(_color.r, _color.g, _color.b, 0.0)


func _ready() -> void:
	add_to_group(&"hazards")
	_beam = GazeBeam.new()
	_beam.soft = true
	add_child(_beam)
	_beam.top_level = true
	_beam.setup(_color, true)
	_beam.width_min = float(_cfg.get("width", 1.1)) * 0.6
	_beam.width_max = float(_cfg.get("width", 1.1))
	_aim = _flat_to_target()


func dismiss() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.queue_free()
	queue_free()


func _flat_to_target() -> Vector3:
	var d := _target.global_position - global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


func _process(delta: float) -> void:
	if _ring == null:  # made here, not in _ready, because the spawner positions the echo after adding it
		_ring = HollowRing.new()  # stays behind to close once the echo has gone
		get_parent().add_child(_ring)
		_ring.global_position = Vector3(global_position.x, 0.0, global_position.z)
	_t += delta
	var fade := minf(_t / 0.3, 1.0) * 0.55
	_sprite.modulate.a = fade
	_face(_aim)
	if not _dashing:
		var frac := clampf(_t / _delay, 0.0, 1.0)
		_locked = frac >= float(_cfg.get("lock", 0.65))
		if not _locked:
			_aim = _flat_to_target()
		var length := float(_cfg.get("distance", 14.0))
		_beam.update_line(global_position, global_position + _aim * length, frac, _locked, _target.global_position)
		if _t >= _delay:
			_dashing = true
			_left = length
			_beam.visible = false
			if _ring != null and is_instance_valid(_ring):
				_ring.call(&"vanish")
			Sfx.play(self, &"swing", -6.0)
		return
	var speed := float(_cfg.get("dash_speed", 40.0))
	var step := minf(speed * delta, _left)
	var before := global_position
	global_position += _aim * step
	_left -= step
	_trail_acc += step
	var color := _color
	while _trail_acc >= 0.5:
		_trail_acc -= 0.5
		Afterimage.spawn(
			_sprite, get_parent(), -_aim * _trail_acc, color, 0.4, 0.45)
	var blocked: bool = not _world.is_on_floor(global_position, -0.2)
	if not _hit_done and _target.state != PlayerActor.State.DASH:
		var reach := float(_cfg.get("width", 1.1)) * 0.5 + float(_target.radius)
		if HollowMoves.segment_hits(before, global_position, _target.global_position, reach):
			_hit_done = true
			var dmg := float(_cfg["damage"]) * float(_world.mods["enemy_damage"])
			if _target.take_damage(dmg, before, float(_cfg.get("knockback", 5.0))):
				_world.on_player_hurt(dmg)
	if _left <= 0.001 or blocked:
		var tween := create_tween()
		tween.tween_property(_sprite, "modulate:a", 0.0, 0.25)
		tween.tween_callback(queue_free)
		set_process(false)


func _face(dir: Vector3) -> void:
	var side := &"e"
	if absf(dir.z) > absf(dir.x):
		side = &"s" if dir.z > 0.0 else &"n"
	var anim := StringName("idle_%s" % side)
	_sprite.flip_h = side == &"e" and dir.x < 0.0
	if _sprite.animation != anim:
		_sprite.play(anim)
