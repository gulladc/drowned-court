extends Node
## The hero's two equipped abilities and the Blood that pays for them: cooldowns, spending, firing and the hits they
## land (hud.gd draws them). The run (slice.gd) feeds it hits, kills and ticks.
## Definitions and the starting loadout live in data/abilities.json (see docs/ABILITIES.md).

signal used(ability_id: String)

const BloodMeter := preload("res://scripts/blood.gd")
const BloodPlague := preload("res://scripts/blood_plague.gd")
const ArcIndicator := preload("res://scripts/arc_indicator.gd")
const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const EnemyActor := preload("res://scripts/enemy.gd")
const Sfx := preload("res://scripts/sfx.gd")
const BLOOD_COLOR := Color(0.75, 0.05, 0.1)
const HIT_COLOR := Color(1.0, 0.35, 0.4)
const PLAGUE_COLOR := Color(0.85, 0.45, 0.55)
const LANE_COLOR := Color(0.7, 0.05, 0.1)
const LANE_SHADER := "res://assets/shaders/gaze_line.gdshader"
const LANE_STEP := 0.2  # how finely the aim lane is traced for pillars and walls
const THIRST_COLOR := Color(0.55, 1.0, 0.6)  # Feral Thirst's heal numbers

var blood := BloodMeter.new()
var defs: Dictionary = {}  # ability id -> definition
var loadout: Array[String] = []  # ability id per slot (slot 0 = ability_1, slot 1 = ability_2)
var cooldowns: Array[float] = []
var thirst_left := 0.0  # seconds of Feral Thirst still running
var _world: Node3D
var _lane: MeshInstance3D  # the hold-to-aim floor lane (see show_aim)
var _primed := -1  # slot whose Blood was paid when its button went down, waiting for the release to fire
var _thirst_leech := 0.0
var _thirst_light: OmniLight3D  # a red glow on the hero while Feral Thirst runs


## `equipped` is the Manor's chosen loadout (meta.gd); empty means the default "loadout" in the JSON.
func setup(world: Node3D, data: Dictionary, equipped: Array[String] = []) -> void:
	_world = world
	blood.setup(data["blood"])
	for def: Dictionary in data["abilities"]:
		defs[str(def["id"])] = def
	var ids: Array = equipped if not equipped.is_empty() else data["loadout"]
	for id: String in ids:
		if not defs.has(id):
			push_error("abilities.json: loadout names unknown ability '%s'" % id)
			continue
		loadout.append(id)
		cooldowns.append(0.0)


func tick(delta: float) -> void:
	blood.tick(delta)
	for i in cooldowns.size():
		cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)
	thirst_left = maxf(thirst_left - delta, 0.0)
	if is_instance_valid(_thirst_light):
		_thirst_light.visible = thirst_left > 0.0
		_thirst_light.light_energy = 1.6 + 0.6 * sin(Time.get_ticks_msec() * 0.012)


func slot_def(slot: int) -> Dictionary:
	return defs[loadout[slot]] if slot < loadout.size() else {}


## 0 right after use, 1 when off cooldown.
func ready_fraction(slot: int) -> float:
	var def := slot_def(slot)
	if def.is_empty():
		return 0.0
	return 1.0 - cooldowns[slot] / maxf(float(def["cooldown"]), 0.01)


func can_use(slot: int) -> bool:
	var def := slot_def(slot)
	if def.is_empty() or cooldowns[slot] > 0.0 or not blood.can_spend(float(def["cost"])):
		return false
	match str(def["kind"]):
		"strike":  # paid in health, and never your last drop of it
			return float(_world.hero.health) > float(def["health_cost"])
		"detonate":  # nothing to burst, nothing spent
			return _infected().size() > 0
	return true


## Whether the ability in `slot` is aimed by holding its button and fires on release ("aim": "hold" in the JSON).
func holds_to_aim(slot: int) -> bool:
	return str(slot_def(slot).get("aim", "")) == "hold"


## While a hold-to-aim button is held: shows the shot's path on the floor from `origin` along `aim`, cut short where a
## pillar or wall would pop it. The first call (the press) pays the Blood if the ability is usable, so the throw is
## locked in however long the aim takes; returns false if it was not.
func show_aim(slot: int, origin: Vector3, aim: Vector2) -> bool:
	if _primed != slot:
		if not holds_to_aim(slot) or not can_use(slot):
			return false
		end_aim()
		blood.spend(float(slot_def(slot)["cost"]))
		_primed = slot
	if aim.length() < 0.01:
		return true
	var def := slot_def(slot)
	if not is_instance_valid(_lane):
		_lane = _make_lane()
	var dir := Vector3(aim.x, 0.0, aim.y).normalized()
	var start := Vector3(origin.x, 0.05, origin.z) + dir * 0.6
	var length := _clear_length(start, dir, float(def["range"]))
	var width := float(def["size"]) * 2.0
	(_lane.mesh as QuadMesh).size = Vector2(width, length)
	# Flat on the floor, local X across the lane and local Y along it. The shader's chevrons point toward -Y, so -Y
	# runs out to the end of the range.
	_lane.global_transform = Transform3D(Basis(-dir.cross(Vector3.UP), -dir, Vector3.UP), start + dir * length * 0.5)
	var mat := _lane.material_override as ShaderMaterial
	mat.set_shader_parameter("half_width", width * 0.5)
	mat.set_shader_parameter("line_length", length)
	_lane.visible = true
	return true


## Drops an aim that never fired (a room change, death): hides the lane and gives the Blood back.
func end_aim() -> void:
	_hide_lane()
	if _primed >= 0:
		blood.value = minf(blood.value + float(slot_def(_primed)["cost"]), blood.maximum)
		_primed = -1


func _hide_lane() -> void:
	if is_instance_valid(_lane):
		_lane.visible = false


## Fires the ability in `slot` from `origin` toward `aim` (floor-plane x, z). Returns whether it fired.
func use(slot: int, origin: Vector3, aim: Vector2) -> bool:
	var def := slot_def(slot)
	if slot == _primed:  # an aimed throw, paid for on the press
		_primed = -1
		_hide_lane()
	elif can_use(slot):
		blood.spend(float(def["cost"]))
	else:
		return false
	cooldowns[slot] = float(def["cooldown"])
	match str(def["kind"]):
		"burst":
			_burst(def, origin)
		"projectile":
			_projectile(def, origin, aim)
		"buff":
			_thirst(def)
		"strike":
			_heavy_strike(def, aim)
		"detonate":
			_hemorrhage(def)
		_:
			push_error("abilities.json: unknown kind '%s'" % def["kind"])
	used.emit(str(def["id"]))
	return true


# ------------------------------------------------------------------ hits ---
## An ability's damage after pacts and the sanity bonus. Abilities never crit and never lifesteal or give Blood.
func damage(base: float) -> float:
	return base * float(_world.hero_damage_mult())


## One ability hit on one enemy; returns the damage dealt. `scale` false: `base` is already final (a burst plague,
## whose rate was scaled when it was cast).
func strike(e: Node3D, base: float, dir: Vector2, knockback: float, scale := true) -> float:
	var dmg := damage(base) if scale else base
	e.take_damage(dmg, dir, knockback)
	_world.director.note_hit(e, dmg)
	_world.spawn_damage_label(
		e.global_position + Vector3(0.0, 1.0, 0.0), int(dmg), HIT_COLOR, _world.director.hit_font_size())
	return dmg


## One pulse of Blood Plague on an infected enemy (called by enemy.gd): no knockback, never interrupts.
func on_plague_tick(e: Node3D, dmg: float) -> void:
	e.take_damage(dmg, Vector2.ZERO, 0.0, false)
	_world.director.note_hit(e, dmg)
	_world.spawn_damage_label(e.global_position + Vector3(0.0, 1.0, 0.0), maxi(int(dmg), 1), PLAGUE_COLOR, 40)


## Called by the run after every swing with its hardest hit (0 if it missed): Feral Thirst heals a share of it.
func on_swing(strongest: float) -> void:
	if thirst_left <= 0.0 or strongest <= 0.0:
		return
	var amount := strongest * _thirst_leech
	_world.hero.heal(amount)
	var at: Vector3 = _world.hero.global_position + Vector3(0.0, 2.2, 0.0)
	_world.spawn_damage_label(at, maxi(roundi(amount), 1), THIRST_COLOR, 40)


func _infected() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for e: Node3D in _world.enemies:
		if e.state != EnemyActor.State.DEAD and float(e.plague_left) > 0.0:
			out.append(e)
	return out


# ----------------------------------------------------------------- kinds ---
## Wave of Blood: every living enemy within the radius is struck at once and pushed away.
func _burst(def: Dictionary, origin: Vector3) -> void:
	var radius := float(def["radius"])
	var hits := 0
	for e: Node3D in _world.enemies.duplicate():
		if e.state == EnemyActor.State.DEAD:
			continue
		var off: Vector3 = e.global_position - origin
		var to_e := Vector2(off.x, off.z)
		if to_e.length() - float(e.radius) > radius:
			continue
		strike(e, float(def["damage"]), to_e, float(def["knockback"]))
		hits += 1
	Sfx.play(_world, &"swing", 0.0)
	if hits > 0:
		Sfx.play(_world, &"hit")
	_world.add_shake(0.5)
	_spawn_ring(origin, radius)


## Blood Plague: a clot that pierces and infects every enemy it passes through.
func _projectile(def: Dictionary, origin: Vector3, aim: Vector2) -> void:
	var dir := Vector3(aim.x, 0.0, aim.y).normalized()
	var shot: Node3D = BloodPlague.new()
	shot.configure(_world, self, dir, def)
	_world.add_child(shot)
	shot.global_position = origin + dir * 0.6
	Sfx.play(_world, &"swing", -3.0)


## Feral Thirst: for `duration` seconds the hardest hit of each swing heals `leech` of its damage (see on_swing).
func _thirst(def: Dictionary) -> void:
	thirst_left = float(def["duration"])
	_thirst_leech = float(def["leech"])
	if not is_instance_valid(_thirst_light):
		_thirst_light = OmniLight3D.new()
		_thirst_light.light_color = Color(1.0, 0.12, 0.15)
		_thirst_light.omni_range = 3.0
		_thirst_light.position = Vector3(0.0, 1.0, 0.5)
		_world.hero.add_child(_thirst_light)
	Sfx.play(_world, &"swing", -2.0)
	_spawn_ring(_world.hero.global_position, 1.2)


## Blood Price: pay health, brace for `windup` seconds (slowed, a red wedge filling on the floor), then one heavy
## strike along the aim locked at the press, from wherever the hero then stands.
func _heavy_strike(def: Dictionary, aim: Vector2) -> void:
	var hero: Node3D = _world.hero
	var cost := float(def["health_cost"])
	hero.health = maxf(float(hero.health) - cost, 1.0)
	hero.health_changed.emit(hero.health, hero.max_health)
	_world.spawn_damage_label(hero.global_position + Vector3(0.0, 2.2, 0.0), int(cost), BLOOD_COLOR, 40)
	var dir := aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT
	var windup := float(def["windup"])
	hero.brace = windup
	hero.brace_speed = float(def["slow"])
	var reach := float(def["range"])
	var wedge := ArcIndicator.make(reach, float(def["arc_degrees"]), BLOOD_COLOR, 0.5, 0.9)
	wedge.rotation.y = atan2(-dir.y, dir.x)
	var mat := wedge.material_override as ShaderMaterial
	mat.set_shader_parameter("pixel_size", 1.0 / SpriteFactory.PIXELS_PER_METER)
	hero.add_child(wedge)
	var fill := wedge.create_tween()
	fill.tween_method(func(t: float) -> void: mat.set_shader_parameter("progress", t), 0.0, 1.0, windup)
	Sfx.play(_world, &"swing", -6.0)
	await _world.get_tree().create_timer(windup, false).timeout
	if not is_instance_valid(wedge):
		return
	wedge.queue_free()
	if _world.is_hero_dead():
		return
	var half_arc := deg_to_rad(float(def["arc_degrees"]) / 2.0)
	var hits := 0
	for e: Node3D in _world.enemies.duplicate():
		if e.state == EnemyActor.State.DEAD:
			continue
		var off: Vector3 = e.global_position - hero.global_position
		var to_e := Vector2(off.x, off.z)
		if to_e.length() - float(e.radius) > reach:
			continue
		if absf(dir.angle_to(to_e)) > half_arc + atan2(float(e.radius), maxf(to_e.length(), 0.01)):
			continue
		strike(e, float(def["damage"]), to_e, float(def["knockback"]))
		hits += 1
	Sfx.play(_world, &"swing", 2.0)
	if hits > 0:
		Sfx.play(_world, &"hit", 2.0)
		_world.slow_motion(0.2, 0.08)
	_world.add_shake(0.8)


## Hemorrhage: every infected enemy takes the rot it had left times `burst_mult`, plus `damage`, at once.
func _hemorrhage(def: Dictionary) -> void:
	for e in _infected():
		var left: float = e.burst_plague()
		strike(e, left * float(def["burst_mult"]) + damage(float(def["damage"])), Vector2.ZERO, 0.0, false)
		_spawn_ring(e.global_position, 1.0 + float(e.radius))
	Sfx.play(_world, &"hit", 2.0)
	_world.add_shake(0.6)


## The burst's look: a red disc that snaps out to the full radius and fades, with a flash of red light.
func _spawn_ring(origin: Vector3, radius: float) -> void:
	var ring := ArcIndicator.make(radius, 360.0, BLOOD_COLOR, 0.6, 1.0)
	var mat := ring.material_override as ShaderMaterial
	mat.set_shader_parameter("pixel_size", 1.0 / SpriteFactory.PIXELS_PER_METER)
	var root := Node3D.new()
	root.add_child(ring)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, 0.0)
	light.light_color = Color(1.0, 0.15, 0.15)
	light.light_energy = 4.0
	light.omni_range = radius * 2.0
	root.add_child(light)
	_world.add_child(root)
	root.global_position = Vector3(origin.x, 0.0, origin.z)
	root.scale = Vector3(0.25, 1.0, 0.25)
	var tween := root.create_tween()
	tween.tween_property(root, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(light, "light_energy", 0.0, 0.35)
	tween.tween_method(func(a: float) -> void: mat.set_shader_parameter("edge_alpha", a), 1.0, 0.0, 0.35)
	tween.tween_method(func(f: float) -> void: mat.set_shader_parameter("fill_strength", f), 0.6, 0.0, 0.35)
	tween.chain().tween_callback(root.queue_free)


## How far a shot from `start` along `dir` flies before a pillar or the floor's edge pops it (at most `reach`).
func _clear_length(start: Vector3, dir: Vector3, reach: float) -> float:
	var d := LANE_STEP
	while d < reach:
		var p := start + dir * d
		if not _world.is_on_floor(p, -0.3):
			return maxf(d - LANE_STEP, LANE_STEP)
		for pillar: Vector3 in _world.pillars:
			if Vector2(p.x - pillar.x, p.z - pillar.z).length() < _world.PILLAR_RADIUS:
				return d
		d += LANE_STEP
	return reach


## The aim lane: a flat ribbon with the Witness stare's look (chevrons running outward), in Blood red.
func _make_lane() -> MeshInstance3D:
	var lane := MeshInstance3D.new()
	lane.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load(LANE_SHADER) as Shader
	mat.set_shader_parameter("tint", LANE_COLOR)
	mat.set_shader_parameter("charge", 0.0)
	mat.set_shader_parameter("lock_white", 0.0)  # keep the chevrons blood red, not white-hot
	mat.set_shader_parameter("pixel_size", 1.0 / SpriteFactory.PIXELS_PER_METER)
	mat.render_priority = 5
	lane.material_override = mat
	lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lane.visible = false
	_world.add_child(lane)
	return lane
