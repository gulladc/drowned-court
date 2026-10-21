extends Node3D
## The player: movement, mouse/stick aim, four-way facing, melee swing, dash with i-frames, health.
## Stats come from data/player.json. The world (slice.gd) provides collision and hit resolution.

signal health_changed(current: float, maximum: float)
signal died

enum State { FREE, ATTACK, DASH, DEAD }

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const Sfx := preload("res://scripts/sfx.gd")
const ArcIndicator := preload("res://scripts/arc_indicator.gd")
const AIM_PLANE_HEIGHT := 1.0  # mouse rays are intersected with a plane at chest height
const ABILITY_ACTIONS: Array[StringName] = [&"ability_1", &"ability_2"]

var stats: Dictionary
var world: Node3D
var camera: Camera3D
var sprite: AnimatedSprite3D
var state := State.FREE
var facing := &"e"  # e, w (east art flipped), n, s
var aim := Vector2.RIGHT  # direction on the floor plane as (x, z); +z is toward the camera
var health := 100.0
var max_health := 100.0
var radius := 0.4
var dash_cooldown := 0.0
var dash_cooldown_max := 1.0
var speed_mult := 1.0  # pact modifiers, set by the run
var brace := 0.0  # seconds left of a heavy strike's wind-up (Blood Price), moving at brace_speed
var brace_speed := 1.0

var _mouse_aiming := true
var _invuln := 0.0
var _flash := 0.0
var _attack_t := 0.0
var _bats: AnimatedSprite3D
var _bats_root: Node3D
var _trail_t := 0.0
var _attack_duration := 0.4
var _attack_done_hit := false
var _attack_aim := Vector2.RIGHT
var _dash_t := 0.0
var _dash_dir := Vector2.RIGHT
var _knock := Vector2.ZERO
var _aim_marker: MeshInstance3D
var _arc_mat: ShaderMaterial
var _arc_flash := 0.0
var _arc_vis := 0.0
var _arc_hint := 0.0
var _last_aim := Vector2.RIGHT
var _aiming := -1  # slot of the hold-to-aim ability whose button is held, or -1


func setup(p_world: Node3D, p_camera: Camera3D, p_stats: Dictionary) -> void:
	world = p_world
	camera = p_camera
	stats = p_stats
	max_health = float(stats["max_health"])
	health = max_health
	radius = float(stats["radius"])
	dash_cooldown_max = float(stats["dash"]["cooldown"])

	sprite = SpriteFactory.make_animated(str(stats["sheet"]))
	add_child(SpriteFactory.stand_sprite(sprite, int(sprite.get_meta("frame_h")), true))

	# Dash form: the vampire dissolves into a bat swarm for the length of the dash.
	_bats = SpriteFactory.make_animated("dash_bats")
	_bats.sprite_frames.set_animation_loop(&"swarm", false)
	_bats_root = SpriteFactory.stand_sprite(_bats, 48, false)
	_bats_root.position.y = 0.35
	_bats_root.visible = false
	add_child(_bats_root)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.3, 0.7)
	light.light_color = Color(0.8, 0.75, 1.0)
	light.light_energy = 0.8
	light.omni_range = 5.0
	add_child(light)

	if bool(stats.get("show_swing_arc", true)):
		_build_swing_arc()
	health_changed.emit(health, max_health)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_aiming = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4:
		_mouse_aiming = false
	elif event is InputEventJoypadButton:
		_mouse_aiming = false


func _process(delta: float) -> void:
	if state == State.DEAD:
		return
	_invuln = maxf(_invuln - delta, 0.0)
	_flash = maxf(_flash - delta, 0.0)
	_arc_flash = maxf(_arc_flash - delta * 5.0, 0.0)
	_update_arc_visibility(delta)
	dash_cooldown = maxf(dash_cooldown - delta, 0.0)
	brace = maxf(brace - delta, 0.0)
	var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_update_aim(move)
	match state:
		State.FREE:
			_tick_free(delta, move)
		State.ATTACK:
			_tick_attack(delta)
		State.DASH:
			_tick_dash(delta)
	_hold_aim()
	_apply_knock(delta)
	_update_visuals()


# ------------------------------------------------------------------- aim ---


## A faint floor wedge matching the real swing (arc and reach), so you can see what a swing will hit.
func _build_swing_arc() -> void:
	var atk: Dictionary = stats["attack"]
	_aim_marker = ArcIndicator.make(
		float(atk["range"]), float(atk["arc_degrees"]), Color(0.8, 0.12, 0.16), 0.22, 0.5)
	_arc_mat = _aim_marker.material_override as ShaderMaterial
	# Just a thin arc at the end of the swing's reach with a small chevron at its centre; no fill.
	_arc_mat.set_shader_parameter("line_only", 1.0)
	_arc_mat.set_shader_parameter("pixel_size", 1.0 / SpriteFactory.PIXELS_PER_METER)
	add_child(_aim_marker)


## The arc is hidden at rest: it shows faintly while you actively aim and fully during a swing.
func _update_arc_visibility(delta: float) -> void:
	if _aim_marker == null:
		return
	if aim.distance_to(_last_aim) > 0.015:
		_arc_hint = 0.6
	_last_aim = aim
	_arc_hint = maxf(_arc_hint - delta, 0.0)
	var want := 0.0
	if state == State.ATTACK:
		want = 1.0
	elif state == State.FREE and _arc_hint > 0.0:
		want = 0.3
	_arc_vis = move_toward(_arc_vis, want, delta * 6.0)
	_aim_marker.visible = _arc_vis > 0.02 and state != State.DEAD
	_arc_mat.set_shader_parameter("edge_alpha", 0.8 * _arc_vis)


func _update_aim(move: Vector2) -> void:
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > 0.35:
		aim = stick.normalized()
	elif _mouse_aiming:
		var m := _mouse_aim()
		if m.length() > 0.25:
			aim = m.normalized()
	elif move.length() > 0.1:
		aim = move.normalized()
	if state == State.FREE:
		facing = _facing_from(aim)


func _mouse_aim() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mp)
	var dir := camera.project_ray_normal(mp)
	var hit: Variant = Plane(Vector3.UP, AIM_PLANE_HEIGHT).intersects_ray(origin, dir)
	if hit == null:
		return Vector2.ZERO
	var p: Vector3 = hit
	return Vector2(p.x - global_position.x, p.z - global_position.z)


func _facing_from(v: Vector2) -> StringName:
	if absf(v.x) >= absf(v.y):
		return &"e" if v.x > 0.0 else &"w"
	return &"s" if v.y > 0.0 else &"n"


# ----------------------------------------------------------------- states ---
func _tick_free(delta: float, move: Vector2) -> void:
	if Input.is_action_just_pressed("dash") and dash_cooldown <= 0.0:
		_start_dash(move)
		return
	if Input.is_action_just_pressed("attack"):
		_start_attack()
		return
	_try_abilities()
	_move(move * float(stats["move_speed"]) * speed_mult * (brace_speed if brace > 0.0 else 1.0), delta)
	_play_dir(&"walk" if move.length() > 0.1 else &"idle")


func _start_attack() -> void:
	state = State.ATTACK
	Sfx.play(self, &"swing", -4.0)
	_attack_aim = aim
	facing = _facing_from(_attack_aim)
	_attack_t = 0.0
	_attack_done_hit = false
	var anim := _dir_anim(&"attack")
	_attack_duration = SpriteFactory.anim_duration(sprite, anim)
	sprite.play(anim)


func _tick_attack(delta: float) -> void:
	var atk: Dictionary = stats["attack"]
	_attack_t += delta
	# A short forward lunge during the swing.
	var lunge_left := clampf(1.0 - _attack_t / float(atk["hit_time"]) / 1.5, 0.0, 1.0)
	_move(_attack_aim * float(atk["lunge"]) * lunge_left, delta)
	if not _attack_done_hit and _attack_t >= float(atk["hit_time"]):
		_attack_done_hit = true
		_arc_flash = 1.0
		world.player_swing(self, _attack_aim, atk)
	var move_in := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# Dash can cancel the swing at any time (even the wind-up) once off cooldown.
	if Input.is_action_just_pressed("dash") and dash_cooldown <= 0.0:
		_start_dash(move_in)
		return
	_try_abilities()
	# After cancel_time, moving hands control back (the swing already landed).
	var cancel_time := float(atk.get("cancel_time", _attack_duration))
	if _attack_done_hit and _attack_t >= cancel_time and move_in.length() > 0.2:
		state = State.FREE
		return
	if _attack_t >= minf(_attack_duration, float(atk.get("max_duration", 99.0))):
		state = State.FREE


## Abilities never stop movement or the swing (not mid-dash). Most fire on the press along the current aim; a
## hold-to-aim one (Blood Plague) shows its path while held and fires on release (see _hold_aim).
func _try_abilities() -> void:
	for slot in ABILITY_ACTIONS.size():
		if slot == _aiming or not Input.is_action_just_pressed(ABILITY_ACTIONS[slot]):
			continue
		if world.aim_ability(slot, aim):
			_aiming = slot
		else:
			world.use_ability(slot, aim)


## Keeps a held ability's lane on the current aim, through a dash too; on release it fires, or right after the dash
## if released mid-dash. The Blood was paid on the press, so the throw always happens.
func _hold_aim() -> void:
	if _aiming < 0:
		return
	if Input.is_action_pressed(ABILITY_ACTIONS[_aiming]):
		world.aim_ability(_aiming, aim)
		return
	if state == State.DASH:
		return
	world.use_ability(_aiming, aim)
	world.aim_ability(-1, aim)  # only refunds if the throw could not happen (mid room change)
	_aiming = -1


func _start_dash(move: Vector2) -> void:
	state = State.DASH
	Sfx.play(self, &"dash", -3.0)
	_dash_dir = move.normalized() if move.length() > 0.1 else aim
	_dash_t = 0.0
	dash_cooldown = dash_cooldown_max
	_invuln = maxf(_invuln, float(stats["dash"]["invuln"]))
	_play_dir(&"walk", true)
	_begin_bats(float(stats["dash"]["duration"]))


func _tick_dash(delta: float) -> void:
	var d: Dictionary = stats["dash"]
	_dash_t += delta
	_move(_dash_dir * float(d["speed"]), delta)
	_trail_t += delta
	if _trail_t >= 0.035:
		_trail_t = 0.0
		_spawn_afterimage()
	if _dash_t >= float(d["duration"]):
		state = State.FREE
		_end_bats()


func _begin_bats(duration: float) -> void:
	# Hard swap, never both forms at once: the vampire vanishes the same frame the swarm appears.
	sprite.visible = false
	_bats_root.visible = true
	_bats.flip_h = _dash_dir.x < 0.0
	_bats.speed_scale = SpriteFactory.anim_duration(_bats, &"swarm") / maxf(duration, 0.05)
	_bats.play(&"swarm")
	_trail_t = 0.0


func _end_bats() -> void:
	if not _bats_root.visible:
		return
	_bats_root.visible = false
	sprite.visible = true


## Short-lived afterimages of the swarm, left along the dash path so the bats read as travelling.
func _spawn_afterimage() -> void:
	var ghost := AnimatedSprite3D.new()
	ghost.sprite_frames = _bats.sprite_frames
	ghost.animation = &"swarm"
	ghost.frame = _bats.frame
	ghost.flip_h = _bats.flip_h
	ghost.modulate.a = 0.55
	var root := SpriteFactory.stand_sprite(ghost, 48, false)
	world.add_child(root)
	root.global_position = global_position + Vector3(0.0, 0.35, 0.0)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.16)
	tween.tween_callback(root.queue_free)


func _move(velocity: Vector2, delta: float) -> void:
	var target := global_position + Vector3(velocity.x, 0.0, velocity.y) * delta
	global_position = world.resolve(target, radius)


func _apply_knock(delta: float) -> void:
	if _knock.length() < 0.05:
		return
	_move(_knock, delta)
	_knock = _knock.lerp(Vector2.ZERO, clampf(10.0 * delta, 0.0, 1.0))


# --------------------------------------------------------------- damage ---
func take_damage(amount: float, from: Vector3, knockback: float) -> bool:
	if state == State.DEAD or _invuln > 0.0:
		return false
	health = maxf(health - amount * float(world.mods["hurt_taken"]), 0.0)
	_invuln = float(stats["hurt_invuln"])
	_flash = 0.14
	var away := Vector2(global_position.x - from.x, global_position.z - from.z)
	_knock = away.normalized() * knockback if away.length() > 0.01 else Vector2.ZERO
	health_changed.emit(health, max_health)
	if health <= 0.0:
		state = State.DEAD
		_aiming = -1
		world.aim_ability(-1, aim)
		if _aim_marker != null:
			_aim_marker.visible = false
		_end_bats()
		Sfx.play(self, &"hero_die")
		died.emit()
	return true


## Applies a new max health (pacts), keeping current health inside it.
func set_max_health(value: float) -> void:
	max_health = value
	health = minf(health, max_health)
	health_changed.emit(health, max_health)


## Scales the swing's reach (pacts); the floor indicator grows with it.
func set_reach_mult(mult: float) -> void:
	if _aim_marker != null:
		_aim_marker.scale = Vector3(mult, 1.0, mult)


func heal(amount: float) -> void:
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


func is_dashing() -> bool:
	return state == State.DASH


# --------------------------------------------------------------- visuals ---
func _dir_anim(base: StringName) -> StringName:
	var art := &"e" if facing == &"w" else facing
	var anim := StringName("%s_%s" % [base, art])
	if sprite.sprite_frames.has_animation(anim):
		return anim
	return StringName("%s_e" % base)


func _play_dir(base: StringName, restart := false) -> void:
	var anim := _dir_anim(base)
	if restart or sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


func _update_visuals() -> void:
	sprite.flip_h = facing == &"w"
	var tint := Color.WHITE
	if state == State.DASH:
		tint = Color(0.55, 0.7, 1.0)
	elif _flash > 0.0:
		tint = Color(1.0, 0.3, 0.3)
	elif _invuln > 0.0 and int(_invuln * 14.0) % 2 == 0:
		tint = Color(0.6, 0.6, 0.7)
	sprite.modulate = tint
	if _aim_marker != null:
		_aim_marker.rotation.y = atan2(-aim.y, aim.x)
		_arc_mat.set_shader_parameter("flash", _arc_flash)
