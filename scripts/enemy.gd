extends Node3D
## A melee enemy driven entirely by a JSON data file (data/enemies/*.json).
## States: IDLE (waiting) -> CHASE -> ATTACK (telegraphed) -> RECOVER -> CHASE. Dies when hp reaches 0.

signal died(enemy: Node3D)
signal phase_entered(index: int)

enum State { IDLE, CHASE, ATTACK, RECOVER, DEAD }

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const ArcIndicator := preload("res://scripts/arc_indicator.gd")
const SealHazard := preload("res://scripts/seal_hazard.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SealPulse := preload("res://scripts/seal_pulse.gd")
const HollowMoves := preload("res://scripts/hollow_moves.gd")
const Afterimage := preload("res://scripts/afterimage.gd")
const DEFAULT_SEAL := "res://assets/vfx/telegraph_seal.png"
const PLAGUE_TICK := 0.5  # Blood Plague deals its damage in pulses this far apart
const PLAGUE_TINT := Color(1.35, 0.8, 0.8)

var data: Dictionary
var world: Node3D
var target: Node3D
var sprite: AnimatedSprite3D
var hp := 10.0
var radius := 0.5
var state := State.IDLE
## When set, _play uses this animation kind ("sing", "attack") instead of the one asked for. Set by components
## (the Cantor's song, a Witness charging its stare); cleared to return to normal behavior.
var anim_override: StringName = &""
var plague_left := 0.0  # seconds of the hero's Blood Plague still to run (0 = not infected)

var _tint := Color.WHITE
var _cooldown := 0.0
var _state_t := 0.0
var _attack_hit_done := false
var _attack_dir := Vector2.RIGHT
var _knock := Vector2.ZERO
var _flash := 0.0
var _telegraph: MeshInstance3D
var _cone_mat: ShaderMaterial
var _tele_nodes: Array[MeshInstance3D] = []
var _tele_cones: Array = []
var _glow: OmniLight3D
var _glow_base := 0.7
var _glow_peak := 0.7
var _flare := 0.0
var _flare_tint := Color(1.7, 1.9, 2.6)
var _attacks: Array = []
var _atk: Dictionary = {}
var _attack_idx := 0
var _last_attack := -1
var _speed_mult := 1.0
var _slow := 0.0  # fraction of move speed lost to a pact's hit-slow
var _slow_t := 0.0
var _cooldown_mult := 1.0
var _directional := false
var _facing := &"e"
var _base_reach := 1.0
var _phases_done: Array[int] = []
var _moves: HollowMoves  # special attack types (dash, wave, echoes), when this enemy has any
var _trail_from := Vector3.INF
var _rest_t := 0.0  # rush enemies: time left in the recovery between rushes
var _rush_t := 0.0
var _strafe_sign := 1.0
var _plague_dps := 0.0
var _plague_acc := 0.0  # infected time not yet dealt as damage
var _plague_light: OmniLight3D  # made on first infection


func setup(p_world: Node3D, p_target: Node3D, p_data: Dictionary) -> void:
	world = p_world
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	target = p_target
	data = p_data
	hp = float(data["hp"])
	radius = float(data["radius"]) * float(data.get("scale", 1.0))
	_attacks = [data["attack"]]
	_attacks.append_array(data.get("extra_attacks", []))
	_atk = _attacks[0]
	for a: Dictionary in _attacks:
		if HollowMoves.handles(a):
			_moves = HollowMoves.new(self)
	_base_reach = float(data["attack"]["range"])
	_directional = bool(data.get("directional", false))
	var t: Array = data.get("tint", [1.0, 1.0, 1.0])
	_tint = Color(float(t[0]), float(t[1]), float(t[2]), float(t[3]) if t.size() > 3 else 1.0)
	_cooldown = randf_range(0.4, 1.2)

	sprite = SpriteFactory.make_animated(str(data["sheet"]))
	var sprite_root := SpriteFactory.stand_sprite(sprite, int(sprite.get_meta("frame_h")), true)
	sprite_root.scale = Vector3.ONE * float(data.get("scale", 1.0))
	add_child(sprite_root)
	sprite.modulate = _tint
	if _tint.a < 1.0:  # translucent enemies (the Hollow Self) are alpha-blended instead of cut out, and cast no shadow
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.shaded = false  # self-lit, so a dark figure still reads against a dark room
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_play(&"idle")

	# Body glow. With a higher "flare_energy" it also flares up during an attack wind-up (the cultist's lantern).
	var glow_cfg: Dictionary = data.get("glow", {})
	var gc: Array = glow_cfg.get("color", [0.25, 0.85, 0.75])
	_glow_base = float(glow_cfg.get("energy", 0.7))
	_glow_peak = float(glow_cfg.get("flare_energy", _glow_base))
	var fc: Array = glow_cfg.get("flare_tint", [1.7, 1.9, 2.6])  # body colour at full flare
	_flare_tint = Color(float(fc[0]), float(fc[1]), float(fc[2]))
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0.0, 1.0, 0.7)
	_glow.light_color = Color(float(gc[0]), float(gc[1]), float(gc[2]))
	_glow.light_energy = _glow_base
	_glow.omni_range = 4.0
	add_child(_glow)

	for atk: Dictionary in _attacks:
		_build_telegraph(atk)
	_telegraph = _tele_nodes[0]
	_cone_mat = _tele_cones[0] as ShaderMaterial


## Builds the floor warning for one attack. Style comes from the attack's own "telegraph" block, else the
## enemy-wide telegraph_cone / telegraph_texture keys: "cone" (fills outward), "seal" (rune art), "none", or a red disc.
func _build_telegraph(atk: Dictionary) -> void:
	var reach := float(atk["range"])
	var style := "disc"
	if atk.has("telegraph"):
		style = str((atk["telegraph"] as Dictionary).get("style", "disc"))
	elif data.has("telegraph_cone"):
		style = "cone"
	elif data.has("telegraph_texture"):
		style = "seal"
	var node := MeshInstance3D.new()
	var cone_mat: ShaderMaterial = null
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var alpha := 0.3
	var spin := 0.0
	match style:
		"cone":
			# A cone that fills outward as the strike winds up, matching the real hit arc.
			var cone: Dictionary = atk.get("telegraph", data.get("telegraph_cone", {}))
			var cc: Array = cone.get("color", [0.55, 0.75, 1.0])
			node.free()
			node = ArcIndicator.make(
				reach, float(atk["arc_degrees"]),
				Color(float(cc[0]), float(cc[1]), float(cc[2])),
				float(cone.get("fill", 0.45)), float(cone.get("edge", 0.6)))
			cone_mat = node.material_override as ShaderMaterial
			cone_mat.set_shader_parameter("solid_fill", 1.0)
			cone_mat.set_shader_parameter("fill_alpha", float(cone.get("fill_alpha", 0.2)))
		"seal":
			# Art telegraph (a rune seal) laid flat on the floor, sized to the attack reach.
			var cfg: Dictionary = atk.get("telegraph", {})
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE * reach * 2.0
			quad.orientation = PlaneMesh.FACE_Y
			node.mesh = quad
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.albedo_texture = load(str(cfg.get("texture", data.get("telegraph_texture", DEFAULT_SEAL)))) as Texture2D
			mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
			alpha = 0.7
			spin = 1.2
			node.material_override = mat
		"none":
			pass  # nothing drawn on the floor (the attack makes its own warnings)
		_:
			var disc := CylinderMesh.new()
			disc.top_radius = reach
			disc.bottom_radius = reach
			disc.height = 0.02
			disc.radial_segments = 32
			node.mesh = disc
			mat.albedo_color = Color(0.95, 0.1, 0.1, 0.0)
			node.material_override = mat
	node.set_meta("alpha", alpha)
	node.set_meta("spin", spin)
	node.set_meta("seal", style == "seal")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position.y = 0.03
	node.visible = false
	add_child(node)
	_tele_nodes.append(node)
	_tele_cones.append(cone_mat)


func _process(delta: float) -> void:
	if state == State.DEAD or target == null:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	_flash = maxf(_flash - delta, 0.0)
	_tick_plague(delta)
	if state == State.DEAD:
		return  # the plague finished it
	_state_t += delta
	var to_target := _to_target()
	var dist := to_target.length()
	match state:
		State.IDLE:
			_play(&"idle")
			if dist < float(data["aggro_range"]):
				state = State.CHASE
		State.CHASE:
			_tick_chase(delta, to_target, dist)
		State.ATTACK:
			_tick_attack(delta)
		State.RECOVER:
			_play(&"idle")
			if _state_t >= 0.25:
				state = State.CHASE
				if data.has("rush"):
					_begin_rest()
	_separate(delta)
	_apply_knock(delta)
	if _directional:
		if state != State.ATTACK:
			_set_facing(to_target, false)
		sprite.flip_h = _facing == &"w"
	else:
		sprite.flip_h = target.global_position.x < global_position.x  # art faces east
	_update_flare(delta)
	_update_trail()
	if _flash > 0.0:
		sprite.modulate = Color(2.0, 2.0, 2.0, minf(_tint.a + 0.25, 1.0))
	else:
		sprite.modulate = _tint.lerp(Color(_flare_tint, _tint.a), _flare * 0.55) if _glow_peak > _glow_base else _tint
	_update_plague_look()


## Eases the flare back down outside the attack wind-up and drives the glow light from it.
func _update_flare(delta: float) -> void:
	if _glow_peak <= _glow_base:
		return
	if state != State.ATTACK:
		_flare = move_toward(_flare, 0.0, delta * 5.0)
	_glow.light_energy = lerpf(_glow_base, _glow_peak, _flare)
	_glow.omni_range = lerpf(4.0, 5.5, _flare)


func _to_target() -> Vector2:
	var d := target.global_position - global_position
	return Vector2(d.x, d.z)


func _tick_chase(delta: float, to_target: Vector2, dist: float) -> void:
	if _rest_t > 0.0:
		_tick_rest(delta, to_target, dist)
		return
	if _cooldown <= 0.0:
		var pick := _pick_attack(maxf(dist - float(target.get("radius")), 0.0))  # standing on the hero counts as 0
		if pick >= 0:
			_start_attack(to_target, pick)
			return
	if data.has("rush"):
		_rush_t += delta
		if _rush_t >= float((data["rush"] as Dictionary)["duration"]):
			_begin_rest()
			return
	if data.has("engage") and not _may_engage(dist):
		_tick_hold(delta, to_target, dist)
		return
	if dist > _base_reach * 0.7:
		_move(to_target.normalized() * _move_speed(), delta)
		_play(&"move")
	else:
		_play(&"idle")


func _move_speed() -> float:
	var slow := _slow if _slow_t > 0.0 else 0.0
	return float(data["speed"]) * _speed_mult * float(world.mods["enemy_speed"]) * (1.0 - slow)


## Rush enemies (data "rush"): after a rush or a bite they back off and catch their breath before charging again.
func _begin_rest() -> void:
	var rush: Dictionary = data["rush"]
	_rest_t = randf_range(float(rush["recover_min"]), float(rush["recover_max"]))
	_rush_t = 0.0


func _tick_rest(delta: float, to_target: Vector2, dist: float) -> void:
	_rest_t -= delta
	var retreat := float((data["rush"] as Dictionary).get("retreat_speed", 0.0))
	if retreat > 0.0 and dist < 6.0:
		_move(-to_target.normalized() * retreat, delta)
		_play(&"move")
	else:
		_play(&"idle")


## Pack discipline (data "engage"): only the `slots` nearest enemies of a kind close in; the rest hold back.
func _may_engage(dist: float) -> bool:
	var closer := 0
	for other: Node3D in world.enemies:
		if other == self or other.state == State.DEAD:
			continue
		var other_data: Dictionary = other.data
		if other_data["id"] != data["id"]:
			continue
		var off := target.global_position - other.global_position
		if other.state == State.ATTACK or Vector2(off.x, off.z).length() < dist:
			closer += 1
	return closer < int((data["engage"] as Dictionary)["slots"])


## Holding back: close to the hold distance, then circle slowly until a slot frees up.
func _tick_hold(delta: float, to_target: Vector2, dist: float) -> void:
	var hold := float((data["engage"] as Dictionary)["hold_distance"])
	var dir := to_target.normalized()
	if dist > hold + 0.5:
		_move(dir * _move_speed(), delta)
	elif dist < hold - 0.5:
		_move(-dir * _move_speed() * 0.5, delta)
	else:
		_move(Vector2(-dir.y, dir.x) * _strafe_sign * _move_speed() * 0.4, delta)
	_play(&"move")


## Chooses which attack to start, or -1 to keep closing in. An attack is eligible when the gap to the hero is
## inside its "use_range" [min, max] (default: within 85% of its reach) and its "from_phase" has been reached.
## Among eligible attacks the pick is weighted ("weight") and never repeats the last one when there is a choice.
func _pick_attack(gap: float) -> int:
	var phase := _phases_done.size()
	var options: Array[int] = []
	for i in _attacks.size():
		var a: Dictionary = _attacks[i]
		if int(a.get("from_phase", 0)) > phase:
			continue
		var window: Array = a.get("use_range", [0.0, float(a["range"]) * 0.85])
		if gap >= float(window[0]) and gap <= float(window[1]):
			options.append(i)
	if options.is_empty():
		return -1
	if options.size() > 1:
		options.erase(_last_attack)
	var total := 0.0
	for i in options:
		total += _weight(i)
	var roll := randf() * total
	for i in options:
		roll -= _weight(i)
		if roll <= 0.0:
			return i
	return options[0]


func _weight(idx: int) -> float:
	var a: Dictionary = _attacks[idx]
	return float(a.get("weight", 1.0))


func _start_attack(to_target: Vector2, idx: int) -> void:
	state = State.ATTACK
	_state_t = 0.0
	_attack_hit_done = false
	_rush_t = 0.0
	_attack_idx = idx
	_last_attack = idx
	_atk = _attacks[idx]
	_attack_dir = to_target.normalized()
	_set_facing(to_target, true)
	_telegraph = _tele_nodes[idx]
	_cone_mat = _tele_cones[idx] as ShaderMaterial
	var attack_anim := _anim_name(&"attack")
	sprite.play(attack_anim)
	# Stretch the animation over the (longer) telegraphed attack so the wind-up is readable.
	var natural := SpriteFactory.anim_duration(sprite, attack_anim)
	sprite.speed_scale = natural / maxf(float(_atk["duration"]), 0.05)
	_telegraph.visible = true
	_telegraph.position.x = 0.0
	if _cone_mat != null:
		_telegraph.rotation.y = atan2(-_attack_dir.y, _attack_dir.x)
	_follow_body(1.0 / 14.0)
	if _moves != null and HollowMoves.handles(_atk):
		_moves.begin(_atk, _attack_dir)


func _tick_attack(delta: float) -> void:
	var atk: Dictionary = _atk
	var hit_time := float(atk["hit_time"])
	var mat := _telegraph.material_override as StandardMaterial3D
	# The danger zone fades in until the hit lands.
	var windup := clampf(_state_t / hit_time, 0.0, 1.0)
	# Flare builds through the wind-up, peaks as the hit lands, then dies away over a quarter second.
	_flare = windup * windup if _state_t < hit_time else maxf(0.0, 1.0 - (_state_t - hit_time) / 0.25)
	if _attack_hit_done:
		pass  # a seal telegraph is busy flaring out (see _detonate_telegraph)
	elif _cone_mat != null:
		_cone_mat.set_shader_parameter("progress", windup)
	elif mat != null:
		mat.albedo_color.a = windup * float(_telegraph.get_meta("alpha"))
		_telegraph.rotation.y = _state_t * float(_telegraph.get_meta("spin"))
	_follow_body(delta)
	var special := _moves != null and HollowMoves.handles(atk)
	if special:
		_moves.tick(atk, _state_t, delta)
	if not _attack_hit_done and _state_t >= hit_time:
		_attack_hit_done = true
		_detonate_telegraph(atk)
		if special:
			_moves.fire(atk)
		elif str(atk.get("type", "melee")) == "seals":
			_spawn_seals(atk)
		else:
			_apply_hit(atk)
	if _attack_hit_done and _state_t < hit_time + 0.2:
		_move(_attack_dir * float(atk.get("lunge", 0.0)), delta)
	if _state_t >= float(atk["duration"]):
		if special:
			_moves.cancel()
		state = State.RECOVER
		_state_t = 0.0
		_cooldown = float(atk["cooldown"]) * _cooldown_mult


## The moment an attack lands. Seal telegraphs go off with the shared green flash and the seal art flares and fades;
## other telegraphs simply disappear.
func _detonate_telegraph(atk: Dictionary) -> void:
	var node := _telegraph
	var mat := node.material_override as StandardMaterial3D
	if not bool(node.get_meta("seal", false)) or mat == null:
		node.visible = false
		return
	SealPulse.play(get_parent(), node.global_position, float(atk["range"]))
	mat.albedo_color = Color(0.5, 1.6, 0.7, 1.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "scale", Vector3(1.2, 1.0, 1.2), 0.3)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(_reset_telegraph.bind(node, mat))


func _reset_telegraph(node: MeshInstance3D, mat: StandardMaterial3D) -> void:
	node.visible = false
	node.scale = Vector3.ONE
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)


## Keeps the telegraph under the body's ground contact, which shifts sideways as the attack art lunges.
func _follow_body(delta: float) -> void:
	var offsets: Array = data.get("telegraph_offsets_x", [])
	if sprite.frame >= offsets.size():
		return
	var side := -1.0 if sprite.flip_h else 1.0
	var want := float(offsets[sprite.frame]) * side
	if _directional and (_facing == &"n" or _facing == &"s"):
		want = 0.0  # the offsets describe the east lunge; the north/south art stays centered
	_telegraph.position.x = lerpf(_telegraph.position.x, want, minf(1.0, 14.0 * delta))


## Attack type "seals": drops rune seals around the room that detonate after a delay. The first lands on the hero,
## the rest are scattered (spaced apart) so the player has to read the floor. Data keys: count, seal_radius,
## seal_delay, seal_stagger (extra delay per seal so they pop in sequence), damage, knockback.
func _spawn_seals(atk: Dictionary) -> void:
	var count := int(atk.get("count", 5))
	var seal_r := float(atk.get("seal_radius", 1.6))
	var delay := float(atk.get("seal_delay", 1.5))
	var stagger := float(atk.get("seal_stagger", 0.15))
	var dmg := float(atk["damage"]) * float(world.mods["enemy_damage"])
	var tex := load(str(atk.get("seal_texture", data.get("telegraph_texture", DEFAULT_SEAL)))) as Texture2D
	var points: Array[Vector3] = []
	var delays: Array[float] = []
	if str(atk.get("pattern", "scatter")) == "spiral":
		_spiral_points(atk, seal_r, delay, stagger, points, delays)
	else:
		points.append(Vector3(target.global_position.x, 0.0, target.global_position.z))
		var tries := 0
		while points.size() < count and tries < 80:
			tries += 1
			var p: Vector3 = world.random_floor_point(seal_r * 0.6)
			var clear := true
			for q in points:
				if p.distance_to(q) < seal_r * 1.5:
					clear = false
					break
			if clear:
				points.append(p)
		for i in points.size():
			delays.append(delay + float(i) * stagger)
	Sfx.play(self, &"wave", -2.0)
	for i in points.size():
		var seal := SealHazard.new()
		seal.configure(world, target, seal_r, delays[i], dmg, float(atk["knockback"]), tex)
		get_parent().add_child(seal)
		seal.global_position = points[i]


## Spiral pattern: `arms` spiral arms wind outward from the boss, starting `start_radius` away and growing by
## `radial_step` per ring, `angle_step` radians apart per ring, turning a random way. Each ring detonates one
## `stagger` after the one before it, so the spiral pulses outward. Seals that would land off the floor are skipped.
func _spiral_points(
	atk: Dictionary, seal_r: float, delay: float, stagger: float, points: Array[Vector3], delays: Array[float]
) -> void:
	var count := int(atk.get("count", 12))
	var arms := maxi(int(atk.get("arms", 2)), 1)
	var start_r := float(atk.get("start_radius", 2.6))
	var radial := float(atk.get("radial_step", 0.55))
	var angle_step := float(atk.get("angle_step", 0.5)) * (1.0 if randf() < 0.5 else -1.0)
	var base := atan2(_attack_dir.y, _attack_dir.x)
	for i in count:
		var ring := floori(float(i) / float(arms))
		var a := base + TAU * float(i % arms) / float(arms) + float(ring) * angle_step
		var r := start_r + float(ring) * radial
		var pos := Vector3(global_position.x + cos(a) * r, 0.0, global_position.z + sin(a) * r)
		if world.is_on_floor(pos, seal_r * 0.3):
			points.append(pos)
			delays.append(delay + float(ring) * stagger)


## Directional art (data: "directional": true) has idle_e/idle_s/idle_n etc.; west is the east art flipped.
func _set_facing(v: Vector2, force: bool) -> void:
	if not _directional:
		return
	var ax := absf(v.x)
	var ay := absf(v.y)
	var horizontal := _facing == &"e" or _facing == &"w"
	if force:
		horizontal = ax >= ay
	elif horizontal and ay > ax * 1.3:
		horizontal = false
	elif not horizontal and ax > ay * 1.3:
		horizontal = true
	if horizontal:
		_facing = &"e" if v.x > 0.0 else &"w"
	else:
		_facing = &"s" if v.y > 0.0 else &"n"


func _anim_name(kind: StringName) -> StringName:
	var base := str(data["anims"][str(kind)])
	if not _directional:
		return StringName(base)
	var art := "e" if _facing == &"w" else str(_facing)
	return StringName("%s_%s" % [base, art])


func _apply_hit(atk: Dictionary) -> void:
	var to_target := _to_target()
	var reach := float(atk["range"]) + float(target.get("radius"))
	if to_target.length() > reach:
		return
	var half_arc := deg_to_rad(float(atk["arc_degrees"]) / 2.0)
	# Arc is checked against where the enemy was facing at the start of the swing, with a little slack.
	if absf(_attack_dir.angle_to(to_target.normalized())) > half_arc + 0.35:
		return
	var dmg := float(atk["damage"]) * float(world.mods["enemy_damage"])
	if target.take_damage(dmg, global_position, float(atk["knockback"])):
		world.on_player_hurt(dmg)
		if data.has("sanity_on_hit"):  # a Witness's touch hurts the mind as well as the body
			world.director.on_witness_melee(float(data["sanity_on_hit"]))


## Public wrappers for components (hollow_moves.gd): slide the body, face a direction, hurt the hero, read the phase.
func slide(velocity: Vector2, delta: float) -> void:
	_move(velocity, delta)


func set_aim(dir: Vector2) -> void:
	_attack_dir = dir.normalized()
	_set_facing(dir, true)


## A pact's hit-slow: bosses only lose half as much.
func apply_slow(fraction: float, seconds: float) -> void:
	_slow = fraction * (0.5 if bool(data.get("boss", false)) else 1.0)
	_slow_t = seconds


func phases_reached() -> int:
	return _phases_done.size()


func hurt_target(atk: Dictionary) -> void:
	var dmg := float(atk["damage"]) * float(world.mods["enemy_damage"])
	if target.take_damage(dmg, global_position, float(atk["knockback"])):
		world.on_player_hurt(dmg)


## Tracer (data "afterimage"): a ghost of the current frame every `spacing` metres of walking.
func _update_trail() -> void:
	if not data.has("afterimage") or state == State.DEAD:
		return
	var cfg: Dictionary = data["afterimage"]
	if not _trail_from.is_finite():
		_trail_from = global_position
	if global_position.distance_to(_trail_from) >= float(cfg.get("spacing", 0.35)):
		_trail_from = global_position
		var c: Array = cfg.get("color", [0.6, 0.35, 1.0])
		Afterimage.spawn(
			sprite, get_parent(), Vector3.ZERO, Color(float(c[0]), float(c[1]), float(c[2])),
			float(cfg.get("life", 0.4)), float(cfg.get("alpha", 0.5)))


func _move(velocity: Vector2, delta: float) -> void:
	var next := global_position + Vector3(velocity.x, 0.0, velocity.y) * delta
	global_position = world.resolve(next, radius, global_position)


## Soft push away from other enemies so they do not stack on one spot.
func _separate(delta: float) -> void:
	for other: Node3D in world.enemies:
		if other == self or other.state == State.DEAD:
			continue
		var d := global_position - other.global_position
		var flat := Vector2(d.x, d.z)
		var min_dist: float = radius + other.radius
		if flat.length() < min_dist:
			var push := flat.normalized() if flat.length() > 0.01 else Vector2.RIGHT
			_move(push * 3.0, delta)


func _apply_knock(delta: float) -> void:
	if _knock.length() < 0.05:
		return
	_move(_knock, delta)
	_knock = _knock.lerp(Vector2.ZERO, clampf(9.0 * delta, 0.0, 1.0))


## `interrupt` = false for damage over time: it still hurts and flashes, but never breaks a wind-up.
func take_damage(amount: float, direction: Vector2, knockback: float, interrupt := true) -> void:
	if state == State.DEAD:
		return
	hp -= amount
	_flash = 0.1
	var resist := clampf(float(data.get("knockback_resist", 0.0)), 0.0, 1.0)
	if state == State.ATTACK and bool(data.get("attack_armor", false)):
		resist = 1.0  # heavy enemies are not shoved out of their own swing
	_knock = direction.normalized() * knockback * (1.0 - resist)
	if state == State.IDLE:
		state = State.CHASE
	_check_phases()
	if hp <= 0.0:
		_die()
	elif interrupt and bool(data["interruptible"]) and state == State.ATTACK:
		_telegraph.visible = false
		state = State.RECOVER
		_state_t = 0.0
		_cooldown = float(_atk["cooldown"]) * 0.6


## Blood Plague: `dps` for `seconds`. A new infection refreshes the time and keeps the stronger of the two rates.
func apply_plague(dps: float, seconds: float) -> void:
	_plague_dps = dps if plague_left <= 0.0 else maxf(_plague_dps, dps)
	plague_left = maxf(plague_left, seconds)
	if _plague_light == null:
		_plague_light = OmniLight3D.new()
		_plague_light.light_color = Color(1.0, 0.08, 0.12)
		_plague_light.omni_range = 2.2 + radius
		_plague_light.position = Vector3(0.0, 0.8, 0.4)
		add_child(_plague_light)


## A throbbing red light on an infected enemy (a tint alone cannot redden teal art), plus a light warm tint.
func _update_plague_look() -> void:
	if _plague_light == null:
		return
	_plague_light.visible = plague_left > 0.0
	if plague_left > 0.0:
		var throb := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009)
		_plague_light.light_energy = 1.5 + 2.0 * throb
		sprite.modulate *= PLAGUE_TINT


## Hemorrhage: ends the infection at once and returns the rot it had left to deal (the caller deals it).
func burst_plague() -> float:
	var left := (plague_left + _plague_acc) * _plague_dps
	plague_left = 0.0
	_plague_acc = 0.0
	return left


func _tick_plague(delta: float) -> void:
	if plague_left <= 0.0:
		return
	var step := minf(delta, plague_left)
	plague_left -= step
	_plague_acc += step
	if _plague_acc >= PLAGUE_TICK or plague_left <= 0.0:
		var dmg := _plague_dps * _plague_acc
		_plague_acc = 0.0
		world.abilities.on_plague_tick(self, dmg)


## Boss phases: when hp falls below a fraction, call in reinforcements (data: phases[].hp_fraction / summon).
func _check_phases() -> void:
	var phases: Array = data.get("phases", [])
	for i in phases.size():
		if i in _phases_done or hp <= 0.0:
			continue
		if hp / float(data["hp"]) <= float(phases[i]["hp_fraction"]):
			_phases_done.append(i)
			_speed_mult *= float(phases[i].get("speed_mult", 1.0))
			_cooldown_mult *= float(phases[i].get("cooldown_mult", 1.0))
			if phases[i].has("summon"):
				world.spawn_enemies(phases[i]["summon"], global_position)
			phase_entered.emit(i)


func _die() -> void:
	state = State.DEAD
	if _moves != null:
		_moves.cancel()
	_telegraph.visible = false
	if bool(data.get("boss", false)):
		for hazard in get_tree().get_nodes_in_group(&"hazards"):
			hazard.dismiss()
	_glow.visible = false
	_spawn_corpse()
	died.emit(self)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3(1.0, 0.0, 1.0), 0.35)
	tween.tween_callback(queue_free)


## Leaves a pile of viscera flat on the floor where the enemy fell; it lingers, then fades away.
func _spawn_corpse() -> void:
	if not data.has("corpse"):
		return
	var cfg: Dictionary = data["corpse"]
	var quad := QuadMesh.new()
	var size := float(cfg.get("size_m", 1.0))
	quad.size = Vector2.ONE * size
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = load(str(cfg["texture"])) as Texture2D
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	mat.roughness = 1.0
	var pile := MeshInstance3D.new()
	pile.add_to_group(&"corpses")
	pile.mesh = quad
	pile.material_override = mat
	pile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pile.scale = Vector3(-0.6 if randf() < 0.5 else 0.6, 1.0, 0.6)  # random mirror for variety; pops up to full size
	get_parent().add_child(pile)
	pile.global_position = Vector3(global_position.x, 0.025, global_position.z)
	var tween := pile.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mat, "albedo_color:a", 1.0, 0.25)
	tween.tween_property(pile, "scale", Vector3(signf(pile.scale.x), 1.0, 1.0), 0.25)
	tween.chain().tween_interval(float(cfg.get("lifetime", 12.0)))
	tween.chain().tween_property(mat, "albedo_color:a", 0.0, 3.0)
	tween.chain().tween_callback(pile.queue_free)


func _play(kind: StringName) -> void:
	var anim := _anim_name(anim_override if anim_override != &"" else kind)
	sprite.speed_scale = 1.0
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)
