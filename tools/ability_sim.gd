extends SceneTree
## Headless checks of Blood and the abilities: Blood from hits and kills, decay out of combat, Wave of Blood's radius,
## cost and cooldown, Blood Plague's impact and damage over time, that the plague never breaks a wind-up, and the
## Training Yard's three: Feral Thirst, Blood Price and Hemorrhage. See docs/ABILITIES.md.
##   godot --headless --path . --fixed-fps 60 -s tools/ability_sim.gd

const EnemyActor := preload("res://scripts/enemy.gd")

var _fails := 0


func _init() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		_fails += 1


func _clear(slice: Node3D) -> void:
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	slice._wave_timer = 9999.0
	slice.pillars.clear()  # keep the shots' flight paths clear whatever room this is
	slice.hero._invuln = 9999.0
	_clear(slice)
	var cfg: Dictionary = (load("res://scripts/sprite_factory.gd") as GDScript).load_json("res://data/abilities.json")
	var ab: Node = slice.abilities
	var blood = ab.blood
	var hero: Node3D = slice.hero
	hero.global_position = Vector3.ZERO

	# --- Blood -------------------------------------------------------------------------------------------------
	_check("Blood starts empty", is_zero_approx(blood.value))
	_check("an ability will not fire without Blood", not slice.use_ability(0, Vector2.RIGHT))
	var thing: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(1.5, 0.0, 0.0))
	slice.player_swing(hero, Vector2.RIGHT, hero.stats["attack"])
	_check("a swing that connects gives per_hit Blood", is_equal_approx(blood.value, float(cfg["blood"]["per_hit"])))
	var before: float = blood.value
	thing.take_damage(9999.0, Vector2.RIGHT, 0.0)
	_check("a kill gives per_kill Blood", is_equal_approx(blood.value - before, float(cfg["blood"]["per_kill"])))
	await create_timer(0.5).timeout
	var bcfg: Dictionary = cfg["blood"]
	blood.value = 50.0
	blood.on_hurt()
	await create_timer(1.0).timeout  # still in combat (decay_delay is longer)
	var slow := 50.0 - float(bcfg["drain_per_second"])
	_check("Blood drains slowly in combat (%.1f, expect ~%.1f)" % [blood.value, slow], absf(blood.value - slow) < 0.5)
	blood.value = 50.0
	blood.on_hurt()
	await create_timer(float(bcfg["decay_delay"]) + 1.0).timeout
	var fast := 50.0 - float(bcfg["drain_per_second"]) * float(bcfg["decay_delay"]) - float(bcfg["decay_per_second"])
	_check("and fast out of combat (%.1f, expect ~%.1f)" % [blood.value, fast], absf(blood.value - fast) < 1.0)

	# --- Wave of Blood (slot 1) -------------------------------------------------------------------------------------
	_clear(slice)
	blood.value = 100.0
	var near: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(2.0, 0.0, 0.0))
	var far: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(-8.0, 0.0, 0.0))
	var wave: Dictionary = ab.slot_def(1)
	var near_hp: float = near.hp
	var far_hp: float = far.hp
	_check("slot 2 is Wave of Blood", str(wave["id"]) == "wave_of_blood")
	_check("Wave of Blood fires", slice.use_ability(1, Vector2.RIGHT))
	_check("it strikes an enemy inside its radius", is_equal_approx(near_hp - near.hp, float(wave["damage"])))
	_check("and spares one outside it", is_equal_approx(far.hp, far_hp))
	_check("it costs its Blood", is_equal_approx(blood.value, 100.0 - float(wave["cost"])))
	_check("it cannot fire again while cooling down", not slice.use_ability(1, Vector2.RIGHT))
	await create_timer(float(wave["cooldown"]) + 0.2).timeout
	_check("its cooldown runs out", ab.ready_fraction(1) >= 1.0)  # Blood drained meanwhile, so not can_use

	# --- Blood Plague (slot 0) ----------------------------------------------------------------------------------
	_clear(slice)
	hero.global_position = Vector3.ZERO
	blood.value = 100.0
	var plague: Dictionary = ab.slot_def(0)
	var victim: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(5.0, 0.0, 0.0))
	var start_hp: float = victim.hp
	_check("slot 1 is Blood Plague", str(plague["id"]) == "blood_plague")
	_check("Blood Plague fires", slice.use_ability(0, Vector2.RIGHT))
	await create_timer(0.6).timeout
	_check("the clot strikes and infects the first enemy", victim.plague_left > 0.0 and victim.hp < start_hp)
	await create_timer(float(plague["dot_seconds"]) + 0.5).timeout
	var expected := float(plague["impact_damage"]) + float(plague["dot_dps"]) * float(plague["dot_seconds"])
	_check("impact plus damage over time adds up (%d of %d)" % [int(start_hp - victim.hp), int(expected)],
		absf(start_hp - victim.hp - expected) < 1.0)
	_check("the infection wears off", is_zero_approx(victim.plague_left))

	# Piercing and range: two enemies in a line are both infected, one past the range is not.
	_clear(slice)
	hero.global_position = Vector3(-6.0, 0.0, 0.0)
	blood.value = 100.0
	ab.cooldowns[0] = 0.0
	var first: Node3D = slice.spawn_enemy_at("cultist", Vector3(-3.0, 0.0, 0.0))
	var second: Node3D = slice.spawn_enemy_at("cultist", Vector3(-0.5, 0.0, 0.0))
	var beyond: Node3D = slice.spawn_enemy_at("cultist", Vector3(3.5, 0.0, 0.0))  # 9.5 m out; the clot flies 7
	for e in [first, second, beyond]:
		e.set_process(false)  # hold still (this also pauses their plague clocks)
	slice.use_ability(0, Vector2.RIGHT)
	await create_timer(1.2).timeout
	_check("the clot pierces: both enemies in its path are infected", first.plague_left > 0.0 and second.plague_left > 0.0)
	_check("it stops at its range", is_zero_approx(beyond.plague_left))
	_clear(slice)

	var cultist: Node3D = slice.spawn_enemy_at("cultist", Vector3(-4.0, 0.0, 3.0))
	cultist.state = EnemyActor.State.ATTACK
	ab.on_plague_tick(cultist, 1.0)
	_check("a plague pulse never breaks a wind-up", cultist.state == EnemyActor.State.ATTACK)
	cultist.take_damage(1.0, Vector2.RIGHT, 0.0)
	_check("(a normal hit still does, on an interruptible enemy)", cultist.state != EnemyActor.State.ATTACK)

	# Hold to aim: holding the button shows the lane and fires nothing; letting go fires along the aim.
	_clear(slice)
	hero.global_position = Vector3.ZERO
	hero.set("_mouse_aiming", false)
	hero.aim = Vector2.LEFT
	blood.value = 100.0
	ab.cooldowns[0] = 0.0
	await process_frame  # press at the start of a frame, before the hero reads input (or "just pressed" is missed)
	Input.action_press(&"ability_1")
	await create_timer(0.3).timeout
	var lane: MeshInstance3D = ab.get("_lane")
	_check("holding Blood Plague shows its aim lane", is_instance_valid(lane) and lane.visible)
	_check("along the aim", is_instance_valid(lane) and lane.global_transform.basis.y.dot(Vector3.RIGHT) > 0.99)
	_check("and fires nothing yet", get_nodes_in_group(&"hero_shots").is_empty() and is_zero_approx(ab.cooldowns[0]))
	_check("its Blood is paid on the press (%.1f)" % blood.value, blood.value < 100.0 - float(plague["cost"]) + 0.01)
	Input.action_release(&"ability_1")
	await process_frame
	await process_frame
	_check("releasing fires it", get_nodes_in_group(&"hero_shots").size() == 1 and ab.cooldowns[0] > 0.0)
	_check("and hides the lane", not lane.visible)
	for shot in get_nodes_in_group(&"hero_shots"):
		shot.free()
	ab.cooldowns[0] = 0.0
	await process_frame
	Input.action_press(&"ability_1")
	await process_frame
	await process_frame
	_check("(aiming again)", lane.visible)
	blood.value = 0.0  # drained away while aiming
	await process_frame
	_check("Blood running dry while aiming keeps the lane", lane.visible)
	Input.action_release(&"ability_1")
	await process_frame
	await process_frame
	_check("and the release still throws", get_nodes_in_group(&"hero_shots").size() == 1)
	for shot in get_nodes_in_group(&"hero_shots"):
		shot.free()
	blood.value = 50.0
	ab.cooldowns[0] = 0.0
	await process_frame
	Input.action_press(&"ability_1")
	await process_frame
	await process_frame
	slice.aim_ability(-1, Vector2.LEFT)  # what a room change or death does to a held aim
	_check("an aim dropped without firing refunds its Blood (%.1f)" % blood.value, blood.value > 49.0)
	Input.action_release(&"ability_1")
	await process_frame
	await process_frame
	for shot in get_nodes_in_group(&"hero_shots"):
		shot.free()

	blood.value = 100.0
	ab.cooldowns[0] = 0.0
	slice.use_ability(0, Vector2.LEFT)
	await process_frame
	var shots := get_nodes_in_group(&"hero_shots").size()
	slice._enter_room(1)
	await process_frame
	_check("a clot in flight is cleared on entering a room", shots == 1 and get_nodes_in_group(&"hero_shots").is_empty())

	await _yard_abilities(slice, cfg)

	slice.queue_free()
	await create_timer(0.5).timeout
	print("ability sim: ", "ALL PASSED" if _fails == 0 else "%d FAILED" % _fails)
	quit(_fails)


func _def(cfg: Dictionary, id: String) -> Dictionary:
	for d: Dictionary in cfg["abilities"]:
		if str(d["id"]) == id:
			return d
	return {}


## The Training Yard's abilities, swapped onto the buttons.
func _yard_abilities(slice: Node3D, cfg: Dictionary) -> void:
	var ab: Node = slice.abilities
	var hero: Node3D = slice.hero
	_clear(slice)
	await process_frame
	hero.global_position = Vector3.ZERO

	# --- Feral Thirst ---------------------------------------------------------------------------------------------
	var thirst := _def(cfg, "feral_thirst")
	ab.loadout[0] = "feral_thirst"
	ab.cooldowns[0] = 0.0
	ab.blood.value = 100.0
	hero.health = 50.0
	var a: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(1.5, 0.0, 0.0))
	var b: Node3D = slice.spawn_enemy_at("cultist", Vector3(1.6, 0.0, 0.7))
	for e in [a, b]:
		e.set_process(false)
	slice.player_swing(hero, Vector2.RIGHT, hero.stats["attack"])
	_check("without Feral Thirst a swing heals nothing", is_equal_approx(hero.health, 50.0))
	_check("Feral Thirst fires", slice.use_ability(0, Vector2.RIGHT))
	_check("and runs for its duration", is_equal_approx(ab.thirst_left, float(thirst["duration"])))
	var hit := float(hero.stats["attack"]["damage"]) * float(slice.hero_damage_mult())
	slice.player_swing(hero, Vector2.RIGHT, hero.stats["attack"])
	var want := 50.0 + hit * float(thirst["leech"])
	_check("a swing into two enemies heals once, from its hardest hit (%.1f, expect %.1f)" % [hero.health, want],
		is_equal_approx(hero.health, want))
	ab.thirst_left = 0.0
	var now: float = hero.health
	slice.player_swing(hero, Vector2.RIGHT, hero.stats["attack"])
	_check("once it runs out, swings stop healing", is_equal_approx(hero.health, now))

	# --- Blood Price ----------------------------------------------------------------------------------------------
	_clear(slice)
	await process_frame
	var price := _def(cfg, "blood_price")
	ab.loadout[1] = "blood_price"
	ab.cooldowns[1] = 0.0
	ab.blood.value = 0.0
	hero.health = 50.0
	var front: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(2.0, 0.0, 0.0))
	var back: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(-2.5, 0.0, 0.0))
	for e in [front, back]:
		e.set_process(false)
	var front_hp: float = front.hp
	_check("Blood Price needs no Blood", slice.use_ability(1, Vector2.RIGHT))
	_check("it costs health at once (%.1f)" % hero.health, is_equal_approx(hero.health, 50.0 - float(price["health_cost"])))
	_check("and slows the hero while it winds up", hero.brace > 0.0 and hero.brace_speed < 1.0)
	_check("nothing is struck during the wind-up", is_equal_approx(front.hp, front_hp))
	await create_timer(float(price["windup"]) + 0.2).timeout
	var heavy := float(price["damage"]) * float(slice.hero_damage_mult())
	_check("then the strike lands (%.1f, expect %.1f)" % [front_hp - front.hp, heavy],
		is_equal_approx(front_hp - front.hp, heavy) or front.state == EnemyActor.State.DEAD)
	_check("only in its arc", is_equal_approx(back.hp, float(back.data["hp"])))
	ab.cooldowns[1] = 0.0
	hero.health = float(price["health_cost"])
	_check("it will not spend your last health", not slice.use_ability(1, Vector2.RIGHT))

	# --- Hemorrhage -----------------------------------------------------------------------------------------------
	_clear(slice)
	await process_frame
	var burst := _def(cfg, "hemorrhage")
	ab.loadout[0] = "blood_plague"
	ab.loadout[1] = "hemorrhage"
	ab.cooldowns[1] = 0.0
	ab.blood.value = 100.0
	var sick: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(3.0, 0.0, 0.0))
	var well: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(-3.0, 0.0, 0.0))
	for e in [sick, well]:
		e.set_process(false)  # holds the plague clock too
	_check("Hemorrhage will not fire with nothing infected", not slice.use_ability(1, Vector2.RIGHT))
	sick.apply_plague(7.0, 4.0)
	var sick_hp: float = sick.hp
	_check("with an infection it fires", slice.use_ability(1, Vector2.RIGHT))
	var boom := 7.0 * 4.0 * float(burst["burst_mult"]) + float(burst["damage"]) * float(slice.hero_damage_mult())
	_check("the infected enemy takes its rot times burst_mult, plus damage (%.1f, expect %.1f)" % [
		sick_hp - sick.hp, boom], absf(sick_hp - sick.hp - boom) < 0.5 or sick.state == EnemyActor.State.DEAD)
	_check("the infection is spent", is_zero_approx(sick.plague_left))
	_check("an uninfected enemy is untouched", is_equal_approx(well.hp, float(well.data["hp"])))
	_check("it costs its Blood", is_equal_approx(ab.blood.value, 100.0 - float(burst["cost"])))
	_clear(slice)
