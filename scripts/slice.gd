extends "res://scripts/style_test.gd"
## Phase 1 vertical slice: the lit gothic room from Phase 0, now with a playable hero, enemies that fight back,
## a dash, drops and endless waves. Builds on style_test.gd (room, lighting, camera) and replaces the demo
## characters. Stats and enemy definitions live in data/*.json.
##
## Controls: WASD / left stick move, mouse / right stick aim, click / J / X attack, Space / A dash.

const Sfx := preload("res://scripts/sfx.gd")
const MenusScript := preload("res://scripts/menus.gd")
const PactMenuScript := preload("res://scripts/pact_menu.gd")
const SanityRules := preload("res://scripts/sanity.gd")
const SanityDirector := preload("res://scripts/sanity_director.gd")
const RunLog := preload("res://scripts/run_log.gd")
const MetaSave := preload("res://scripts/meta.gd")
const RunPurse := preload("res://scripts/run_purse.gd")
const CoinDrops := preload("res://scripts/coin_drops.gd")
const PlayerActor := preload("res://scripts/player.gd")
const EnemyActor := preload("res://scripts/enemy.gd")
const AbilitiesScript := preload("res://scripts/abilities.gd")
const HudScript := preload("res://scripts/hud.gd")
const RoomShape := preload("res://scripts/room_shape.gd")
const SanctumShop := preload("res://scripts/sanctum_shop.gd")

const PILLAR_RADIUS := 0.55
const POTION_SIZE_M := 0.65
const PICKUP_HEAL := 20.0
const POTION_LIFETIME := 12.0  # a dropped potion fades away after this long, so waiting to avoid overhealing loses it
const POTION_BLINK := 3.0  # it flickers for this long before it goes
const POTIONS_PER_ROOM := 2  # drops stop for the room once this many have fallen, however many enemies die
const HIT_SLOW_TIME := 1.5  # seconds a pact's hit-slow lasts
const CAM_VIEW := Vector2(9.0, 6.0)  # half the floor the camera shows around its target; bigger rooms scroll
const CAM_FOLLOW := 4.0
# Pact effects that add together instead of multiplying (see _on_pact_chosen).
const ADDITIVE_MODS := ["lifesteal", "crit_chance", "insane_damage", "regen", "kill_heal", "hit_slow"]

var hero: Node3D
var menus: CanvasLayer
var pact_menu: CanvasLayer
var shop: Node  # the butler's shop in the Sanctum (sanctum_shop.gd)
var enemies: Array[Node3D] = []
var enemy_defs: Dictionary = {}
var pillars: Array[Vector3] = []
var rooms: Dictionary = {}
var shape := RoomShape.new()
var force_shape := ""  # testing: every room takes this shape (an id in data/room_shapes.json)
var run_order: Array = []
var room_index := 0
var pact_pool: Array[Dictionary] = []
var pacts_taken: Array[Dictionary] = []
var scars: Array[String] = []
var run_log := RunLog.new()  # one line per finished run in user://run_log.jsonl (see run_log.gd)
var meta := MetaSave.new()  # the Manor's saved state: restored rooms, coin at home (see meta.gd, docs/MANOR.md)
var purse := RunPurse.new()  # coin carried this run; at risk until sent home from the Sanctum or a victory
var coin_drops: Node3D
var sanity: SanityRules  # the director owns it; this is a shortcut
var director: Node3D
var abilities: AbilitiesScript  # the two equipped abilities and the Blood that pays for them
var hud: HudScript  # globes, sanity bar, ability boxes (see hud.gd)
var mods := {
	"damage": 1.0, "move_speed": 1.0, "max_health": 1.0, "dash_cooldown": 1.0, "attack_range": 1.0,
	"lifesteal": 0.0, "pickup_heal": 1.0, "enemy_speed": 1.0, "enemy_damage": 1.0, "drop_chance": 1.0,
	"hurt_taken": 1.0, "sanity_loss": 1.0,
	"crit_chance": 0.0, "insane_damage": 0.0, "regen": 0.0, "kill_heal": 0.0, "hit_slow": 0.0,
	"coin_gain": 1.0, "blood_gain": 1.0,
}


var _shape_rng := RandomNumberGenerator.new()
var _pickups: Array[Node3D] = []
var _room_drops := 0
var _room: Dictionary = {}
var _start_room := ""
var _room_done := false
var _wave_i := -1
var _transitioning := false
var _sanctum_heal := 0.3
var _base_max_health := 100.0
var _base_dash_cd := 0.7
var _pillar_root: Node3D
var _door: Node3D
var _door_glow: MeshInstance3D
var _door_light: OmniLight3D
var _door_open := false
var _altar: Node3D
var _pact_label: Label
var _boss_root: Control
var _boss_fill: ColorRect
var _boss_name: Label
var _fade: ColorRect
var _wave_timer := 0.0
var _shake := 0.0
var _hitstop_depth := 0
var _hero_dead := false
var _wave_label: Label
var _message: Label
var _hurt_flash: ColorRect
var _coin_label: Label
var _settled := false
var _offered: Array = []  # the pact cards on the altar now
var _base_time_scale := 1.0
var _slowmo_id := 0


func _ready() -> void:
	_shape_rng.randomize()
	light_rng.randomize()
	super()
	_load_enemy_defs()
	_load_run_data()
	_pillar_root = Node3D.new()
	add_child(_pillar_root)
	hero = PlayerActor.new()
	add_child(hero)
	hero.setup(self, cam, SpriteFactory.load_json("res://data/player.json"))
	director.attach_hero(hero)
	hero.health_changed.connect(_on_health_changed)
	hero.died.connect(_on_hero_died)
	abilities = AbilitiesScript.new()
	add_child(abilities)
	abilities.setup(self, SpriteFactory.load_json("res://data/abilities.json"), meta.loadout)
	abilities.used.connect(func(id: String) -> void: run_log.ability_used(id))
	help_label.text = (
		"WASD move   mouse aim   click/J attack   Space dash   hold Q/right click, E abilities   Esc pause   "
		+ "(pad: sticks move/aim, X attack, A dash, hold B, Y abilities, Start pause)")
	_base_max_health = hero.max_health
	_base_dash_cd = hero.dash_cooldown_max
	_build_hud()
	menus = MenusScript.new()
	menus.coin_at_risk = func() -> int: return 0 if _settled else purse.carried
	add_child(menus)
	pact_menu = PactMenuScript.new()
	add_child(pact_menu)
	pact_menu.chosen.connect(_on_pact_chosen)
	pact_menu.reroll_requested.connect(_on_pact_reroll)
	shop = SanctumShop.new()
	add_child(shop)
	shop.setup(self, meta.vendor_perks())
	coin_drops = CoinDrops.new()
	coin_drops.hero = hero
	add_child(coin_drops)
	coin_drops.collected.connect(_on_coin_collected)
	_build_door()
	_build_altar()
	_apply_meta()
	_enter_room(maxi(run_order.find(_start_room), 0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if hero != null and is_instance_valid(hero) and room_index > 0:  # quit or restarted mid-run
		_settle_run("abandoned")
		run_log.finish("abandoned", hero.health, hero.max_health, sanity.value, _coin_report())


## The base class builds demo characters here; the slice spawns real actors in _ready instead.
func _build_characters() -> void:
	pass


## Pillars are per room (see _rebuild_pillars), so the base class's fixed ones are skipped.
func _build_pillars() -> void:
	pass


func _load_enemy_defs() -> void:
	var dir := DirAccess.open("res://data/enemies")
	if dir == null:
		push_error("missing res://data/enemies")
		return
	for file in dir.get_files():
		if file.ends_with(".json"):
			var def := SpriteFactory.load_json("res://data/enemies/%s" % file)
			enemy_defs[str(def["id"])] = def


# ------------------------------------------------------------------- world ---
## True when `pos` is on the floor at least `margin` m from the walls and the room shape's cuts. A negative margin
## checks a shot in the air, which flies over pits (see room_shape.gd).
func is_on_floor(pos: Vector3, margin: float) -> bool:
	return shape.contains(pos, margin)


## A random spot on the floor at least `margin` m from the walls (boss seals use it to scatter).
func random_floor_point(margin: float) -> Vector3:
	return shape.random_point(margin)


## Keeps an actor inside the room, out of its masonry and pits and out of the pillars. Called by every actor when it
## moves; `from` (where it was) lets a chaser that walks into a pit slide around it.
func resolve(pos: Vector3, radius: float, from := Vector3.INF) -> Vector3:
	var p := Vector3(
		clampf(pos.x, -room_size.x / 2.0 + 0.8, room_size.x / 2.0 - 0.8),
		0.0,
		clampf(pos.z, -room_size.y / 2.0 + 0.6, room_size.y / 2.0 - 0.6)
	)
	p = shape.push_out(p, radius, from)
	for c in pillars:
		var d := Vector2(p.x - c.x, p.z - c.z)
		var min_d := radius + PILLAR_RADIUS
		if d.length() < min_d:
			var n := d.normalized() if d.length() > 0.001 else Vector2.RIGHT
			p.x = c.x + n.x * min_d
			p.z = c.z + n.y * min_d
	return p


## Called by the player when a swing connects: damages every living enemy inside the arc.
func player_swing(attacker: Node3D, dir: Vector2, atk: Dictionary) -> void:
	var hits := 0
	var strongest := 0.0  # Feral Thirst drinks once per swing, from its hardest hit
	var half_arc := deg_to_rad(float(atk["arc_degrees"]) / 2.0)
	for e in enemies.duplicate():
		if e.state == EnemyActor.State.DEAD:
			continue
		var off: Vector3 = e.global_position - attacker.global_position
		var to_e := Vector2(off.x, off.z)
		var dist: float = to_e.length()
		if dist - e.radius > float(atk["range"]) * float(mods["attack_range"]):
			continue
		var slack: float = atan2(e.radius, maxf(dist, 0.01))  # wide enemies count when any part is in the arc
		if absf(dir.angle_to(to_e.normalized())) > half_arc + slack:
			continue
		var dmg := float(atk["damage"]) * hero_damage_mult()
		var crit := randf() < float(mods["crit_chance"])
		if crit:
			dmg *= 2.0
		e.take_damage(dmg, to_e, float(atk["knockback"]))
		if float(mods["hit_slow"]) > 0.0:
			e.apply_slow(float(mods["hit_slow"]), HIT_SLOW_TIME)
		director.note_hit(e, dmg)
		spawn_damage_label(
			e.global_position + Vector3(0.0, 1.0, 0.0), int(dmg), Color(1.0, 0.9, 0.35) if crit else director.hit_color(),
			director.hit_font_size() + (6 if crit else 0))
		if float(mods["lifesteal"]) > 0.0:
			hero.heal(dmg * float(mods["lifesteal"]))
		abilities.blood.on_hit()
		strongest = maxf(strongest, dmg)
		hits += 1
	abilities.on_swing(strongest)
	if hits > 0:
		Sfx.play(self, &"hit")
		_shake = maxf(_shake, 0.35)
		_hit_stop(0.05)


## Called by the player when an ability button is pressed (see abilities.gd). Returns whether it fired.
func use_ability(slot: int, aim: Vector2) -> bool:
	if _hero_dead or _transitioning:
		return false
	return abilities.use(slot, hero.global_position, aim)


## Called by the player when an ability button goes down and every frame while it is held; slot -1 hides the aim
## lane and refunds an aim that never fired. Returns whether `slot` is a hold-to-aim ability that is aiming (its Blood
## is paid on the press); the player fires an ability that returns false on the press, as before.
func aim_ability(slot: int, aim: Vector2) -> bool:
	if slot < 0 or _hero_dead or _transitioning:
		abilities.end_aim()
		return false
	return abilities.show_aim(slot, hero.global_position, aim)


## Everything that scales the hero's damage right now: pacts, the sanity bonus, the insane-damage pact (not crits).
func hero_damage_mult() -> float:
	return float(mods["damage"]) * sanity.damage_mult() * _insane_bonus()


## Pact "insane_damage": extra damage while the mind is Fraying or Broken (the states that show phantoms).
func _insane_bonus() -> float:
	return 1.0 + float(mods["insane_damage"]) if sanity.has_flag("phantoms") else 1.0


func on_player_hurt(amount: float) -> void:
	run_log.hurt(amount * float(mods["hurt_taken"]))
	director.on_player_hurt()
	abilities.blood.on_hurt()
	Sfx.play(self, &"hurt")
	_shake = maxf(_shake, 0.7)
	_hit_stop(0.07)
	spawn_damage_label(hero.global_position + Vector3(0.0, 1.0, 0.0), int(amount), Color(1.0, 0.35, 0.35))
	_hurt_flash.color.a = 0.35
	var tween := create_tween()
	tween.tween_property(_hurt_flash, "color:a", 0.0, 0.35)


func _on_enemy_died(e: Node3D) -> void:
	enemies.erase(e)
	run_log.killed()
	abilities.blood.on_kill()
	Sfx.play(self, &"enemy_die", -2.0)
	if float(mods["kill_heal"]) > 0.0 and not _hero_dead:
		hero.heal(float(mods["kill_heal"]))
		spawn_damage_label(
			hero.global_position + Vector3(0.0, 1.0, 0.0), int(mods["kill_heal"]), Color(0.5, 1.0, 0.6))
	if _room_drops < POTIONS_PER_ROOM and randf() < float(e.data["drop_chance"]) * float(mods["drop_chance"]):
		_room_drops += 1
		_spawn_pickup(e.global_position)
	var coin_range: Array = e.data.get("coin", [])
	if coin_range.size() == 2:
		var value := roundi(randf_range(float(coin_range[0]), float(coin_range[1])) * float(mods["coin_gain"]))
		if value > 0:
			coin_drops.spawn(e.global_position, value)


# -------------------------------------------------------------------- run ---
func _load_run_data() -> void:
	var run := SpriteFactory.load_json("res://data/run.json")
	run_order = run["rooms"]
	director = SanityDirector.new()
	add_child(director)
	director.setup(self, float(run["sanity_max"]))
	sanity = director.sanity
	_sanctum_heal = float(run["sanctum_heal_fraction"])
	_start_room = str(run.get("start_room", ""))  # testing: jump straight to a room id, e.g. "boss"
	for id: String in run_order:
		rooms[id] = SpriteFactory.load_json("res://data/rooms/%s.json" % id)
	var dir := DirAccess.open("res://data/pacts")
	if dir != null:
		for file in dir.get_files():
			if file.ends_with(".json"):
				pact_pool.append(SpriteFactory.load_json("res://data/pacts/%s" % file))
	var locked := meta.locked_pact_ids()  # the Library unlocks the rest as it is restored
	var open_pool: Array[Dictionary] = []
	for pact in pact_pool:
		if not locked.has(str(pact["id"])):
			open_pool.append(pact)
	pact_pool = open_pool


func _enter_room(index: int) -> void:
	room_index = index
	_room = rooms[run_order[index]]
	run_log.room_entered(index + 1, hero.health, hero.max_health, sanity.value)
	shop.room_entered()
	_refresh_pact_label()
	_room_done = false
	_room_drops = 0
	_wave_i = -1
	_wave_timer = 1.2
	for e in enemies:
		e.queue_free()
	enemies.clear()
	for orb in _pickups:
		orb.queue_free()
	_pickups.clear()
	coin_drops.clear()
	for pile in get_tree().get_nodes_in_group(&"corpses"):
		pile.queue_free()
	for hazard in get_tree().get_nodes_in_group(&"hazards"):
		hazard.queue_free()
	for shot in get_tree().get_nodes_in_group(&"hero_shots"):
		shot.queue_free()
	director.clear_room()
	_fit_room()
	_rebuild_pillars()
	var start: Array = _room["hero_start"]
	hero.global_position = shape.nearest(Vector3(float(start[0]), 0.0, float(start[1])), 0.8)
	cam.position = _camera_goal()
	_set_door_open(false)
	var is_sanctum := str(_room["type"]) == "sanctum"
	_altar.visible = is_sanctum
	if _room.has("shrine"):
		var at := shape.nearest(Vector3(float(_room["shrine"][0]), 0.0, float(_room["shrine"][1])), 1.2)
		director.build_shrine([at.x, at.z])
	show_message(str(_room["name"]), 2.0)
	if is_sanctum:
		_open_sanctum()


## Each room has its own size ("size": [w, h] in its data, else the default) and takes one of its "shapes" at random
## (room_shape.gd): rebuild the floor, walls, cuts, candles and haze for it. The camera follows the hero in a room too
## big to show at once.
func _fit_room() -> void:
	room_size = Vector2(ROOM_W, ROOM_H)
	if _room.has("size"):
		room_size = Vector2(float(_room["size"][0]), float(_room["size"][1]))
	shape.choose(_room, room_size, _shape_rng, force_shape)
	run_log.room_shaped(shape.id)
	for child in room_root.get_children():
		child.queue_free()
	candle_lights.clear()
	candle_base_energy.clear()
	atmo.forget_room()
	_build_floor_and_walls()
	_build_candles_and_haze()
	_door.position.z = -room_size.y / 2.0 + 0.45


## Where the camera wants to be: over the hero, but never showing past the room's walls (the middle of a small room).
func _camera_goal() -> Vector3:
	var at := _view_centre(hero.global_position)
	var tilt := deg_to_rad(CAM_TILT_DEG)
	return Vector3(at.x, 0.5, at.y + 0.5) + Vector3(0.0, sin(tilt), cos(tilt)) * CAM_DISTANCE


func _view_centre(p: Vector3) -> Vector2:
	var half := room_size / 2.0
	var x := clampf(p.x, -half.x + CAM_VIEW.x, half.x - CAM_VIEW.x) if half.x > CAM_VIEW.x else 0.0
	var z := clampf(p.z, -half.y + CAM_VIEW.y, half.y - CAM_VIEW.y) if half.y > CAM_VIEW.y else 0.0
	return Vector2(x, z)


func _build_room_shape() -> void:
	shape_candles = shape.build(room_root, room_wall_mat, WALL_HEIGHT)


func _candle_ok(p: Vector3) -> bool:
	return shape.contains(p, 0.6)


func _north_face(x: float) -> float:
	return shape.north_face(x, 0.8)


func _rebuild_pillars() -> void:
	for child in _pillar_root.get_children():
		child.queue_free()
	pillars.clear()
	var tex := load("res://assets/props/pillar.png") as Texture2D
	for pos: Array in _room["pillars"]:
		var at := Vector3(float(pos[0]), 0.0, float(pos[1]))
		if not shape.contains(at, PILLAR_RADIUS + 1.6):  # this shape cut it away, or left no room to pass between
			continue
		pillars.append(at)
		var sprite := Sprite3D.new()
		sprite.texture = tex
		var pillar := SpriteFactory.stand_sprite(sprite, tex.get_height(), true)
		pillar.position = at
		_pillar_root.add_child(pillar)


func _start_next_wave() -> void:
	_wave_i += 1
	var waves: Array = _room["waves"]
	if _wave_i >= waves.size():
		_room_cleared()
		return
	spawn_enemies(waves[_wave_i], Vector3.INF)
	_wave_timer = 1.5  # pause before the next wave starts, once this one is dead
	Sfx.play(self, &"wave", -6.0, 0.0)
	if waves.size() > 1 and str(_room["type"]) != "boss":
		show_message("Wave %d of %d" % [_wave_i + 1, waves.size()], 1.5)


func _room_cleared() -> void:
	_room_done = true
	coin_drops.pull_all()
	if str(_room["type"]) == "boss":
		_transitioning = true
		await get_tree().create_timer(2.0).timeout
		var summary := _settle_run("victory")
		run_log.finish("victory", hero.health, hero.max_health, sanity.value, _coin_report())
		menus.show_result(
			"VICTORY", "The Drowned Matriarch is no more.\n" + summary, Color(0.95, 0.8, 0.35), "Descend again")
		return
	show_message("The way is open", 2.0)
	_set_door_open(true)


## Spawns a group ({enemy id: count}); `near` = Vector3.INF spawns away from the hero, otherwise around that point.
func spawn_enemies(group: Dictionary, near: Vector3) -> void:
	for id: String in group:
		for i in int(group[id]):
			_spawn_enemy(id, near)


func _spawn_enemy(id: String, near: Vector3) -> Node3D:
	var def: Dictionary = enemy_defs[id]
	var pos := Vector3.ZERO
	for attempt in 30:
		if near.is_finite():
			pos = near + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		else:
			pos = shape.random_point(1.5)
		var view := _view_centre(hero.position)  # in a big room, only where the camera will show it
		var seen := absf(pos.x - view.x) < CAM_VIEW.x - 1.0 and absf(pos.z - view.y) < CAM_VIEW.y - 0.5
		if near.is_finite() or (seen and Vector2(pos.x - hero.position.x, pos.z - hero.position.z).length() > 7.0):
			break
	return _add_enemy(def, pos)


## Spawns an enemy at (as near as the floor allows) an exact spot; used for scripted encounters like the final stand.
func spawn_enemy_at(id: String, pos: Vector3) -> Node3D:
	var def: Dictionary = enemy_defs[id]
	return _add_enemy(def, shape.nearest(pos, 1.5))


func _add_enemy(def: Dictionary, pos: Vector3) -> Node3D:
	pos = resolve(pos, float(def["radius"]) * float(def.get("scale", 1.0)))
	var e: Node3D = EnemyActor.new()
	e.position = pos
	add_child(e)
	e.setup(self, hero, def)
	e.died.connect(_on_enemy_died)
	director.on_enemy_spawned(e, def)
	enemies.append(e)
	return e


# ---------------------------------------------------------- door and sanctum ---
func _build_door() -> void:
	_door = Node3D.new()
	_door.position = Vector3(0.0, 0.0, -room_size.y / 2.0 + 0.45)
	add_child(_door)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.2, 0.19, 0.25)
	stone.roughness = 0.9
	var parts: Array = [
		[Vector3(0.45, 3.2, 0.5), Vector3(-1.1, 1.6, 0.0)],
		[Vector3(0.45, 3.2, 0.5), Vector3(1.1, 1.6, 0.0)],
		[Vector3(2.65, 0.5, 0.5), Vector3(0.0, 3.2, 0.0)],
	]
	for part: Array in parts:
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		box.mesh = mesh
		box.material_override = stone
		box.position = part[1]
		_door.add_child(box)
	_door_glow = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 2.9)
	_door_glow.mesh = quad
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.55, 0.3, 0.95, 0.55)
	_door_glow.material_override = glow
	_door_glow.position = Vector3(0.0, 1.45, -0.05)
	_door.add_child(_door_glow)
	_door_light = OmniLight3D.new()
	_door_light.position = Vector3(0.0, 1.5, 0.8)
	_door_light.light_color = Color(0.6, 0.35, 1.0)
	_door_light.omni_range = 6.0
	_door_light.light_energy = 0.0
	_door.add_child(_door_light)


func _set_door_open(open: bool) -> void:
	_door_open = open
	_door_glow.visible = open
	_door_light.light_energy = 2.2 if open else 0.0


func _build_altar() -> void:
	_altar = Node3D.new()
	_altar.position = Vector3(0.0, 0.0, -2.2)
	add_child(_altar)
	var base := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.4, 0.8, 1.0)
	base.mesh = mesh
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.25, 0.23, 0.3)
	base.material_override = stone
	base.position = Vector3(0.0, 0.4, 0.0)
	_altar.add_child(base)
	var flame := OmniLight3D.new()
	flame.position = Vector3(0.0, 1.4, 0.3)
	flame.light_color = Color(0.9, 0.15, 0.2)
	flame.light_energy = 2.0
	flame.omni_range = 6.0
	_altar.add_child(flame)
	_altar.visible = false


## The Sanctum heals, then the butler's shop opens (spend, send coin home, or keep it), then the pact offer.
func _open_sanctum() -> void:
	hero.heal(hero.max_health * _sanctum_heal)
	sanity.restore(float(sanity.cfg["sanctum_restore"]))
	await get_tree().create_timer(0.8).timeout
	await shop.visit()
	_refresh_pact_label()
	_offer_pacts([])


## Three pacts not yet taken, avoiding the ids in `skip` (the cards a reroll replaces) while enough others remain.
func _offer_pacts(skip: Array[String]) -> void:
	var taken_ids: Array[String] = []
	for taken in pacts_taken:
		taken_ids.append(str(taken["id"]))
	var candidates: Array[Dictionary] = []
	var spare: Array[Dictionary] = []
	for pact in pact_pool:
		if not taken_ids.has(str(pact["id"])):
			(spare if skip.has(str(pact["id"])) else candidates).append(pact)
	candidates.shuffle()
	spare.shuffle()
	_offered = (candidates + spare).slice(0, 3)
	if _offered.is_empty():
		_set_door_open(true)
		return
	pact_menu.offer(_offered, sanity, director.final_stand.can_trigger(), shop.reroll_offer())


func _on_pact_reroll() -> void:
	if not shop.buy(SanctumShop.REROLL):
		return
	var skip: Array[String] = []
	for pact in _offered:
		skip.append(str(pact["id"]))
	_offer_pacts(skip)


func _on_pact_chosen(pact: Dictionary) -> void:
	if pact.is_empty():  # the player refused every offer
		_set_door_open(true)
		return
	run_log.pact_taken(str(pact.get("id", "")), sanity.value)
	var cost := sanity.effective_loss(float(pact["sanity_cost"]))  # the rate the mind has now, before any curse applies
	_apply_effects(pact["effects"])
	apply_mods()
	pacts_taken.append(pact)
	_refresh_pact_label()
	show_message(str(pact["name"]), 2.0)
	_set_door_open(true)
	# Paid last, at the rate the mind had before this pact's curse applies. A pact the mind cannot bear empties it,
	# which starts the final stand (the door stays shut until it is won).
	sanity.lose_exact(cost)


## Folds an effects dictionary (a pact's, or a restored Manor room's) into the run's mods.
func _apply_effects(effects: Dictionary) -> void:
	for key: String in effects:
		if ADDITIVE_MODS.has(key):
			mods[key] = float(mods[key]) + float(effects[key])
		else:
			mods[key] = float(mods[key]) * float(effects[key])


## Starts the run with the perks of every restored Manor room (their effects use the same keys as pacts).
func _apply_meta() -> void:
	for fx in meta.active_effects():
		_apply_effects(fx)
	apply_mods()
	hero.health = hero.max_health
	refresh_hp()


## A lasting penalty for the rest of the run (the final stand's scar): its mods multiply in like a pact's curse.
func add_scar(scar_name: String, effects: Dictionary) -> void:
	for key: String in effects:
		mods[key] = float(mods[key]) * float(effects[key])
	scars.append(scar_name)
	apply_mods()
	_refresh_pact_label()


func _refresh_pact_label() -> void:
	var names: Array[String] = []
	for taken in pacts_taken:
		names.append(str(taken["name"]))
	var text := "Pacts: " + ", ".join(names) if not names.is_empty() else ""
	if not scars.is_empty():
		text += ("   " if text != "" else "") + "Scars: " + ", ".join(scars)
	if shop != null and not shop.active_buffs().is_empty():
		text += ("   " if text != "" else "") + ", ".join(shop.active_buffs())
	_pact_label.text = text


## Pushes pact mods and the current sanity state's bonuses onto the hero.
func apply_mods() -> void:
	hero.set_max_health(_base_max_health * float(mods["max_health"]))
	hero.speed_mult = float(mods["move_speed"]) * sanity.move_mult()
	hero.dash_cooldown_max = _base_dash_cd * float(mods["dash_cooldown"])
	hero.set_reach_mult(float(mods["attack_range"]))
	sanity.loss_mult = float(mods["sanity_loss"])
	abilities.blood.gain_mult = float(mods["blood_gain"])


## Sanity hit zero. The first time this happens in a run it starts the final stand (see final_stand.gd); a second
## emptying of the mind ends the run.
func on_unmoored() -> void:
	if _hero_dead:
		return
	if director.final_stand.can_trigger():
		director.final_stand.begin()
		return
	_hero_dead = true
	hero.state = PlayerActor.State.DEAD
	var summary := _settle_run("unmoored")
	run_log.finish("unmoored", hero.health, hero.max_health, sanity.value, _coin_report())
	await get_tree().create_timer(1.2).timeout
	menus.show_result(
		"UNMOORED", "Your mind gave way in room %d of %d.\n%s" % [room_index + 1, run_order.size(), summary],
		Color(0.5, 0.9, 0.7), "Try again")


## Settles the coin for a finished run (a victory banks what is still carried, anything else loses it), records the
## run in the Manor's save, and returns the line the result screen shows. Safe to call twice; the first call counts.
func _settle_run(outcome: String) -> String:
	if _settled:
		return ""
	_settled = true
	if outcome == "victory":
		meta.add_coin(purse.bank())
	else:
		purse.lose()
	meta.record_run(outcome, room_index + 1)
	var text := "Coin: %d sent home" % purse.banked
	if purse.lost > 0:
		text += ", %d lost" % purse.lost
	return text + "   (%d at the Manor)" % meta.coin


func _coin_report() -> Dictionary:
	return {
		"coin_earned": purse.earned, "coin_banked": purse.banked, "coin_lost": purse.lost, "coin_spent": purse.spent,
		"bought": shop.bought, "loadout": abilities.loadout}


func _on_coin_collected(value: int, at: Vector3) -> void:
	purse.earn(value)
	Sfx.play(self, &"pickup", -8.0)
	spawn_damage_label(at + Vector3(0.0, 0.6, 0.0), value, Color(1.0, 0.85, 0.35), 40)


func _advance_room() -> void:
	_transitioning = true
	var out := create_tween()
	out.tween_property(_fade, "color:a", 1.0, 0.35)
	await out.finished
	_enter_room(room_index + 1)
	var back := create_tween()
	back.tween_property(_fade, "color:a", 0.0, 0.35)
	await back.finished
	_transitioning = false


# ----------------------------------------------------------------- pickups ---
func _spawn_pickup(pos: Vector3) -> void:
	var orb := Node3D.new()
	orb.position = Vector3(pos.x, 0.0, pos.z)
	var tex := load("res://assets/vfx/potion.png") as Texture2D
	var sprite := Sprite3D.new()
	sprite.texture = tex
	var visual := SpriteFactory.stand_sprite(sprite, tex.get_height(), false)
	# The art is 48 px (1.5 m at world scale), too big for a pickup: shrink it to ~0.65 m.
	var shrink := POTION_SIZE_M / (tex.get_width() / SpriteFactory.PIXELS_PER_METER)
	sprite.pixel_size = shrink / SpriteFactory.PIXELS_PER_METER
	sprite.position.y = tex.get_height() * sprite.pixel_size / 2.0
	visual.position.y = 0.3
	orb.add_child(visual)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.6, 0.0)
	light.light_color = Color(1.0, 0.2, 0.25)
	light.light_energy = 0.9
	light.omni_range = 3.0
	orb.add_child(light)
	orb.set_meta("spawned", time)
	add_child(orb)
	_pickups.append(orb)


func _update_pickups() -> void:
	for orb in _pickups.duplicate():
		var age := time - float(orb.get_meta("spawned"))
		if age >= POTION_LIFETIME:
			_pickups.erase(orb)
			orb.queue_free()
			continue
		orb.get_child(0).position.y = 0.3 + 0.1 * sin(age * 3.0)
		orb.visible = age < POTION_LIFETIME - POTION_BLINK or int(age * 8.0) % 2 == 0
		var d := Vector2(orb.position.x - hero.position.x, orb.position.z - hero.position.z)
		if not _hero_dead and d.length() < 0.9:
			hero.heal(PICKUP_HEAL * float(mods["pickup_heal"]))
			run_log.potion()
			Sfx.play(self, &"pickup", -2.0)
			var healed := int(PICKUP_HEAL * float(mods["pickup_heal"]))
			spawn_damage_label(hero.global_position + Vector3(0.0, 1.0, 0.0), healed, Color(0.5, 1.0, 0.6))
			_pickups.erase(orb)
			orb.queue_free()


# ------------------------------------------------------------------- tick ---
func _tick(delta: float) -> void:
	cam.position = cam.position.lerp(_camera_goal(), clampf(CAM_FOLLOW * delta, 0.0, 1.0))
	if not _hero_dead and not _transitioning:
		run_log.tick(delta, sanity.value)
	_update_pickups()
	_update_shake(delta)
	director.update_always(delta)
	_update_hud()
	if _hero_dead or _transitioning:
		return
	director.update_active(delta)
	abilities.tick(delta)
	if float(mods["regen"]) > 0.0 and not enemies.is_empty():  # no healing up for free once the room is clear
		hero.heal(float(mods["regen"]) * delta)
	if director.final_stand.active:
		return  # the Hollow Self fight owns the room: no waves, no door
	if _door_open:
		var to_door := hero.global_position - _door.global_position
		if Vector2(to_door.x, to_door.z).length() < 1.5 and room_index + 1 < run_order.size():
			_advance_room()
		return
	if str(_room["type"]) == "sanctum" or _room_done:
		return
	if enemies.is_empty():
		_wave_timer -= delta
		if _wave_timer <= 0.0:
			_start_next_wave()


## Screen shake, never lowering a stronger one already running.
func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func is_hero_dead() -> bool:
	return _hero_dead


## Redraws the health readout from the hero's real health (ends a hallucinated number).
func refresh_hp() -> void:
	_on_health_changed(hero.health, hero.max_health)


## Shows a false health bar fill (a hallucination); `fraction` is 0..1.
func set_hp_fill_fraction(fraction: float) -> void:
	hud.set_health_fill(fraction)


func _update_shake(delta: float) -> void:
	_shake = maxf(_shake - delta * 1.6, 0.0)
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.2
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.2


## Freezes the game for a few real-time milliseconds on impact.
func _hit_stop(duration: float) -> void:
	_hitstop_depth += 1
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_depth -= 1
	if _hitstop_depth <= 0:
		_hitstop_depth = 0
		Engine.time_scale = _base_time_scale


## Brief slow motion (real-time seconds) for dramatic beats; hit-stop still works on top of it.
func slow_motion(scale: float, seconds: float) -> void:
	_slowmo_id += 1
	var mine := _slowmo_id
	_base_time_scale = scale
	if _hitstop_depth <= 0:
		Engine.time_scale = scale
	await get_tree().create_timer(seconds, true, false, true).timeout
	if mine != _slowmo_id:
		return  # a newer slow-motion owns the clock now
	_base_time_scale = 1.0
	if _hitstop_depth <= 0:
		Engine.time_scale = 1.0


func spawn_damage_label(pos: Vector3, amount: int, color: Color, size := 56) -> void:
	var label := Label3D.new()
	label.text = str(amount)
	label.font_size = size
	label.pixel_size = 0.01
	label.outline_size = 14
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.position = pos + Vector3(randf_range(-0.3, 0.3), 1.0, 0.0)
	add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y + 1.0, 0.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.chain().tween_callback(label.queue_free)


# --------------------------------------------------------------------- HUD ---
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_hurt_flash = ColorRect.new()
	_hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt_flash.color = Color(0.8, 0.0, 0.0, 0.0)
	layer.add_child(_hurt_flash)

	hud = HudScript.new()
	layer.add_child(hud)
	hud.setup(abilities)

	# Top left: what this run has bargained away, then the controls.
	_pact_label = Label.new()
	_pact_label.position = Vector2(12.0, 10.0)
	_pact_label.add_theme_font_size_override("font_size", 14)
	_pact_label.modulate = Color(1.0, 1.0, 1.0, 0.75)
	layer.add_child(_pact_label)
	help_label.position = Vector2(12.0, 32.0)

	_boss_root = Control.new()
	_boss_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_root.position = Vector2(-200.0, 56.0)
	_boss_root.visible = false
	layer.add_child(_boss_root)
	var boss_bg := ColorRect.new()
	boss_bg.size = Vector2(400.0, 14.0)
	boss_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	_boss_root.add_child(boss_bg)
	_boss_fill = ColorRect.new()
	_boss_fill.position = Vector2(2.0, 2.0)
	_boss_fill.size = Vector2(396.0, 10.0)
	_boss_fill.color = Color(0.45, 0.2, 0.7)
	boss_bg.add_child(_boss_fill)
	_boss_name = Label.new()
	_boss_name.position = Vector2(0.0, -26.0)
	_boss_name.add_theme_font_size_override("font_size", 18)
	_boss_root.add_child(_boss_name)

	_wave_label = Label.new()
	_wave_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wave_label.position = Vector2(-220.0, 12.0)
	_wave_label.add_theme_font_size_override("font_size", 16)
	layer.add_child(_wave_label)

	_coin_label = Label.new()
	_coin_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_coin_label.position = Vector2(-220.0, 36.0)
	_coin_label.add_theme_font_size_override("font_size", 16)
	_coin_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	layer.add_child(_coin_label)

	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message.position = Vector2(-200.0, 110.0)
	_message.size = Vector2(400.0, 60.0)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 44)
	_message.modulate.a = 0.0
	layer.add_child(_message)

	director.build_banner(layer)

	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	layer.add_child(_fade)


func _on_health_changed(current: float, maximum: float) -> void:
	if hud != null:
		hud.set_health(current, maximum)


func _update_hud() -> void:
	var dash: float = 1.0 - hero.dash_cooldown / maxf(hero.dash_cooldown_max, 0.01)
	var sanity_text := "%s  %d" % [str(sanity.state["label"]), int(sanity.value)]
	hud.refresh(sanity.fraction(), sanity_text, director.state_color(sanity.state), dash)
	if director.lie_left > 0.0:
		hud.set_health_text(director.lie_text)
	_coin_label.text = "Coin %d" % purse.carried
	var kind := str(_room["type"])
	if kind == "sanctum":
		_wave_label.text = "Sanctum"
	else:
		_wave_label.text = "Room %d/%d     enemies %d" % [room_index + 1, run_order.size(), enemies.size()]
	var boss: Node3D = null
	for e in enemies:
		if bool(e.data.get("boss", false)):
			boss = e
			break
	_boss_root.visible = boss != null
	if boss != null:
		_boss_fill.size.x = 396.0 * clampf(boss.hp / float(boss.data["hp"]), 0.0, 1.0)
		_boss_name.text = str(boss.data["name"])


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(_message, "modulate:a", 0.0, 0.5)


func _on_hero_died() -> void:
	_hero_dead = true
	var summary := _settle_run("death")
	run_log.finish("death", 0.0, hero.max_health, sanity.value, _coin_report())
	await get_tree().create_timer(1.2).timeout
	var subtitle := "You fell in room %d of %d." % [room_index + 1, run_order.size()]
	if director.final_stand.active:
		subtitle = "Your Hollow Self took your place."
	menus.show_result("YOU DIED", subtitle + "\n" + summary, Color(0.85, 0.15, 0.2), "Try again")
