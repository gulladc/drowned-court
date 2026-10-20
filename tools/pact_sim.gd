extends SceneTree
## Headless check of the pacts that add new effects: godot --headless --path . --fixed-fps 60 -s tools/pact_sim.gd

func _init() -> void:
	_run.call_deferred()


func _pact(slice: Node3D, id: String) -> void:
	for p: Dictionary in slice.pact_pool:
		if p["id"] == id:
			slice._on_pact_chosen(p)


func _run() -> void:
	Engine.set_meta(&"meta_tiers", {"library": 3})  # every pact unlocked, so the Library's locked ones can be tested
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	Engine.remove_meta(&"meta_tiers")
	slice._wave_timer = 9999.0
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice.director.final_stand.used = true  # keep the sim away from the final stand
	# Hymn: regen, only while enemies remain
	_pact(slice, "choir_hymn")
	slice.hero.health = 50.0
	await create_timer(2.0).timeout
	print("regen, room clear: hp 50 -> ", snappedf(slice.hero.health, 0.1), " (expect 50: no healing once the room is clear)")
	var far: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(-8.0, 0.0, 4.0))
	far.set_process(false)
	await create_timer(2.0).timeout
	print("regen, enemy alive: hp 50 -> ", snappedf(slice.hero.health, 0.1), " (expect ~52.4)")
	far.queue_free()
	slice.enemies.erase(far)
	slice.hero.health = 50.0
	# Lullaby: slow + Third Eye: crits (force 100%)
	_pact(slice, "choir_lullaby")
	slice.mods["crit_chance"] = 1.0
	var e: Node3D = slice.spawn_enemy_at("drowned_thing", Vector3(2.0, 0.0, 0.0))
	slice.hero.global_position = Vector3(0.0, 0.0, 0.0)
	var hp_before: float = e.hp
	slice.player_swing(slice.hero, Vector2(1.0, 0.0), {"arc_degrees": 180.0, "range": 4.0, "damage": 10.0, "knockback": 1.0})
	print("crit hit: ", hp_before - e.hp, " (expect 20 at lucid x damage 0.85 x2 = 17)  slow=", e._slow, " t=", e._slow_t)
	# Lunacy: insane bonus only when fraying
	slice.mods["crit_chance"] = 0.0
	_pact(slice, "moon_lunacy")
	print("insane bonus (state ", slice.sanity.state["id"], " value ", snappedf(slice.sanity.value, 0.1), "): ", slice._insane_bonus())
	slice.sanity.lose_exact(slice.sanity.value - 30.0)  # Fraying, but not empty
	await create_timer(0.3).timeout
	print("insane bonus fraying: ", slice._insane_bonus(), " state=", slice.sanity.state["id"], " loss_mult=", slice.mods["sanity_loss"])
	# Feast: kill heal
	slice.sanity.restore(60.0)
	_pact(slice, "pale_feast")
	slice.hero.health = 40.0
	e.take_damage(9999.0, Vector2(1.0, 0.0), 0.0)
	await create_timer(0.3).timeout
	print("dead=", slice._hero_dead, " hero state=", slice.hero.state, " enemies=", slice.enemies.size())
	print("kill heal: hp 40 ->", snappedf(slice.hero.health, 0.1), " (expect ~48 plus regen)")
	quit()
