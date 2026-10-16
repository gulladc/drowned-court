extends Node
## The hero's two equipped abilities and the Blood that pays for them: cooldowns, spending, firing, the hits they
## land, and their HUD (Blood bar and one box per slot). The run (slice.gd) feeds it hits, kills and ticks.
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

var blood := BloodMeter.new()
var defs: Dictionary = {}  # ability id -> definition
var loadout: Array[String] = []  # ability id per slot (slot 0 = ability_1, slot 1 = ability_2)
var cooldowns: Array[float] = []
var _world: Node3D
var _blood_fill: ColorRect
var _blood_label: Label
var _slot_fills: Array[ColorRect] = []
var _slot_labels: Array[Label] = []


func setup(world: Node3D, data: Dictionary) -> void:
	_world = world
	blood.setup(data["blood"])
	for def: Dictionary in data["abilities"]:
		defs[str(def["id"])] = def
	for id: String in data["loadout"]:
		if not defs.has(id):
			push_error("abilities.json: loadout names unknown ability '%s'" % id)
			continue
		loadout.append(id)
		cooldowns.append(0.0)


func tick(delta: float) -> void:
	blood.tick(delta)
	for i in cooldowns.size():
		cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)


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
	return not def.is_empty() and cooldowns[slot] <= 0.0 and blood.can_spend(float(def["cost"]))


## Fires the ability in `slot` from `origin` toward `aim` (floor-plane x, z). Returns whether it fired.
func use(slot: int, origin: Vector3, aim: Vector2) -> bool:
	if not can_use(slot):
		return false
	var def := slot_def(slot)
	blood.spend(float(def["cost"]))
	cooldowns[slot] = float(def["cooldown"])
	match str(def["kind"]):
		"burst":
			_burst(def, origin)
		"projectile":
			_projectile(def, origin, aim)
		_:
			push_error("abilities.json: unknown kind '%s'" % def["kind"])
	used.emit(str(def["id"]))
	return true


# ------------------------------------------------------------------ hits ---
## An ability's damage after pacts and the sanity bonus. Abilities never crit and never lifesteal or give Blood.
func damage(base: float) -> float:
	return base * float(_world.hero_damage_mult())


## One ability hit on one enemy; returns the damage dealt.
func strike(e: Node3D, base: float, dir: Vector2, knockback: float) -> float:
	var dmg := damage(base)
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


## Blood Plague: a clot that infects the first enemy it touches.
func _projectile(def: Dictionary, origin: Vector3, aim: Vector2) -> void:
	var dir := Vector3(aim.x, 0.0, aim.y).normalized()
	var shot: Node3D = BloodPlague.new()
	shot.configure(_world, self, dir, def)
	_world.add_child(shot)
	shot.global_position = origin + dir * 0.6
	Sfx.play(_world, &"swing", -3.0)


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


# ------------------------------------------------------------------- HUD ---
## A Blood bar at `at` (same size as the dash and sanity bars) and, under it, one box per equipped ability showing
## its name and cost, refilling over its cooldown.
func build_hud(layer: CanvasLayer, at: Vector2) -> void:
	var blood_bg := ColorRect.new()
	blood_bg.position = at
	blood_bg.size = Vector2(120.0, 6.0)
	blood_bg.color = Color(0.0, 0.0, 0.0, 0.65)
	layer.add_child(blood_bg)
	_blood_fill = ColorRect.new()
	_blood_fill.position = Vector2(1.0, 1.0)
	_blood_fill.size = Vector2(0.0, 4.0)
	_blood_fill.color = BLOOD_COLOR
	blood_bg.add_child(_blood_fill)
	_blood_label = Label.new()
	_blood_label.position = at + Vector2(126.0, -4.0)
	_blood_label.add_theme_font_size_override("font_size", 13)
	layer.add_child(_blood_label)
	for slot in loadout.size():
		var slot_bg := ColorRect.new()
		slot_bg.position = at + Vector2(130.0 * slot, 14.0)
		slot_bg.size = Vector2(124.0, 18.0)
		slot_bg.color = Color(0.0, 0.0, 0.0, 0.65)
		layer.add_child(slot_bg)
		var fill := ColorRect.new()
		fill.position = Vector2(2.0, 2.0)
		fill.size = Vector2(120.0, 14.0)
		slot_bg.add_child(fill)
		_slot_fills.append(fill)
		var label := Label.new()
		label.position = Vector2(6.0, -1.0)
		label.add_theme_font_size_override("font_size", 12)
		label.text = "%s  %d" % [str(slot_def(slot)["name"]), int(slot_def(slot)["cost"])]
		slot_bg.add_child(label)
		_slot_labels.append(label)


func update_hud() -> void:
	if _blood_fill == null:
		return
	_blood_fill.size.x = 118.0 * blood.fraction()
	_blood_label.text = "Blood  %d" % int(blood.value)
	for slot in _slot_fills.size():
		var charge := ready_fraction(slot)
		var usable := can_use(slot)
		_slot_fills[slot].size.x = 120.0 * charge
		if usable:
			_slot_fills[slot].color = Color(0.55, 0.06, 0.1)
		elif charge >= 1.0:
			_slot_fills[slot].color = Color(0.25, 0.08, 0.1)  # off cooldown, not enough Blood
		else:
			_slot_fills[slot].color = Color(0.22, 0.22, 0.26)
		_slot_labels[slot].modulate.a = 1.0 if usable else 0.55
