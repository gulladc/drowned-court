extends SceneTree
## Headless checks of the Manor meta layer: save and load, restoring tiers, perks reaching a run, the Library's pact
## unlocks, the Training Yard (ability unlocks, the loadout and the Blood Basin), coin drops, banking at the Sanctum
## and losing what is carried on death.
##   godot --headless --path . --fixed-fps 60 -s tools/manor_sim.gd

const MetaSave := preload("res://scripts/meta.gd")

var _fails := 0


func _init() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		_fails += 1


## Holds a direction for `frames` frames through the real input path and returns where the hero ended up.
func _walk(manor: Node3D, dir: Vector2, frames: int) -> Vector3:
	var x_action := &"move_right" if dir.x > 0.0 else &"move_left"
	var z_action := &"move_down" if dir.y > 0.0 else &"move_up"
	if dir.x != 0.0:
		Input.action_press(x_action)
	if dir.y != 0.0:
		Input.action_press(z_action)
	for i in frames:
		await process_frame
	Input.action_release(x_action)
	Input.action_release(z_action)
	await process_frame
	return manor.hero.global_position


func _run() -> void:
	# --- save, restore, load -------------------------------------------------------------------------------------
	var path := "user://manor_sim_save.json"
	DirAccess.remove_absolute(path)
	Engine.set_meta(&"meta_path", path)
	var m := MetaSave.new()
	_check("a fresh save starts empty", m.coin == 0 and m.tier_of("library") == 0)
	m.add_coin(200)
	var bought: bool = m.restore("chapel")
	_check("restoring Chapel tier 1 (120) with 200 coin works", bought and m.tier_of("chapel") == 1)
	_check("restoring spends the coin (120)", m.coin == 80)
	_check("cannot afford Chapel tier 2 (350)", not m.can_restore("chapel"))
	m.add_coin(2000)
	for i in 5:
		m.restore("crypt")
	_check("the Crypt stops at its last tier", m.tier_of("crypt") == 3 and m.next_tier("crypt").is_empty())
	m.record_run("victory", 5)
	var again := MetaSave.new()
	_check("the save reloads", again.coin == m.coin and again.tier_of("crypt") == 3 and again.wins == 1)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var broken := MetaSave.new()
	_check("a corrupt save starts fresh instead of crashing", broken.coin == 0)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bad")
	Engine.remove_meta(&"meta_path")

	# --- the Training Yard and the loadout ------------------------------------------------------------------------
	DirAccess.remove_absolute(path)
	Engine.set_meta(&"meta_path", path)
	var yard := MetaSave.new()
	yard.add_coin(5000)
	_check("only the starters are unlocked at first", yard.unlocked_ability_ids() == ["blood_plague", "wave_of_blood"])
	_check("the default loadout is the starters", yard.loadout == ["blood_plague", "wave_of_blood"])
	var built: bool = yard.ability_info("feral_thirst").has("kind")
	_check("a tier teaching an unbuilt ability cannot be bought", built or (
		not yard.tier_ready("training_yard") and not yard.can_restore("training_yard")
		and not yard.restore("training_yard")))
	_check("swapping the two buttons is saved", yard.set_loadout(["wave_of_blood", "blood_plague"]))
	_check("the same ability twice is refused", not yard.set_loadout(["wave_of_blood", "wave_of_blood"]))
	_check("a locked or unknown ability is refused", not yard.set_loadout(["feral_thirst", "blood_plague"]))
	var reload := MetaSave.new()
	_check("the loadout reloads", reload.loadout == ["wave_of_blood", "blood_plague"])
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"coin": 3, "loadout": ["gone_ability", "blood_plague"]}))
	f.close()
	_check("a saved loadout that no longer fits falls back to the default",
		MetaSave.new().loadout == ["blood_plague", "wave_of_blood"])
	DirAccess.remove_absolute(path)
	Engine.remove_meta(&"meta_path")

	# --- pact unlocks ------------------------------------------------------------------------------------------
	var fresh := MetaSave.new()
	_check("headless runs never persist", not fresh.persist)
	_check("all six unlockable pacts start locked", fresh.locked_pact_ids().size() == 6)
	Engine.set_meta(&"meta_tiers", {"library": 2})
	var lib := MetaSave.new()
	_check("Library tier 2 unlocks four pacts", lib.unlocked_pact_ids().size() == 4 and lib.locked_pact_ids().size() == 2)

	# --- perks and coin in a real run ----------------------------------------------------------------------------
	Engine.set_meta(&"meta_tiers", {"library": 1, "chapel": 2, "crypt": 3})
	Engine.set_meta(&"meta_loadout", ["wave_of_blood", "blood_plague"])
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	_check("the run equips the Manor's loadout", slice.abilities.loadout == ["wave_of_blood", "blood_plague"])
	Engine.remove_meta(&"meta_loadout")
	_check("Crypt 3 gives +33% max health (133)", absi(int(slice.hero.max_health) - 133) <= 1)
	_check("the hero starts the run at full health", is_equal_approx(slice.hero.health, slice.hero.max_health))
	_check("Chapel 2 cuts sanity loss to 81%", absf(float(slice.mods["sanity_loss"]) - 0.81) < 0.001)
	_check("Crypt 3 makes potions heal 20% more", absf(float(slice.mods["pickup_heal"]) - 1.2) < 0.001)
	_check("the Sanctum's pool is 6 starting pacts + 2 from the Library", slice.pact_pool.size() == 8)

	slice._wave_timer = 9999.0
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	var thing = slice.spawn_enemy_at("drowned_thing", slice.hero.global_position + Vector3(1.0, 0.0, 0.0))
	thing.take_damage(9999.0, Vector2.RIGHT, 0.0)
	await create_timer(1.5).timeout
	_check("killing an enemy drops coin that the hero collects", slice.purse.carried >= 4 and slice.purse.carried <= 7)

	var carried: int = slice.purse.carried
	slice._enter_room(3)  # the Sanctum
	await create_timer(1.2).timeout
	_check("the Sanctum opens the butler's shop", slice.shop.menu.is_open())
	_check("entering the Sanctum banks nothing by itself", slice.purse.carried == carried and slice.purse.banked == 0)
	slice.shop.menu._on_bank()
	_check("sending it home banks the carried coin", slice.purse.carried == 0 and slice.purse.banked == carried)
	_check("the banked coin reaches the Manor", slice.meta.coin == carried)
	slice.shop.menu._on_leave()
	await process_frame
	_check("walking on opens the pact offer", slice.pact_menu.is_open())
	slice.pact_menu._pick({})
	await process_frame

	slice.purse.earn(25)
	var summary: String = slice._settle_run("death")
	_check("dying loses the unbanked coin", slice.purse.lost == 25 and slice.purse.carried == 0)
	_check("the result line says so", summary.contains("25 lost"))
	_check("settling twice counts once", slice._settle_run("death") == "" and slice.meta.runs == 1)

	# --- scene flow: Manor -> run -> Manor ---------------------------------------------------------------------------
	slice.queue_free()
	await process_frame
	change_scene_to_file("res://scenes/manor.tscn")
	await create_timer(0.8).timeout
	var manor: Node3D = current_scene
	_check("the Manor is the scene after changing to it", manor != null and manor.name == "Manor")
	_check("the open hall holds every room above ground plus the Blood Basin", manor.stations.size() == 5)
	manor.hero.global_position = Vector3(-5.0, 0.0, -4.5)
	await process_frame
	var lib_walls: Dictionary = {}
	for g: Dictionary in manor.map._fade_groups:
		if g["areas"] == ["library"]:
			lib_walls = g
	_check("the wall hiding the Library floor is solid from the hall",
		not lib_walls.is_empty() and lib_walls["alpha"] == 1.0)
	var reached := await _walk(manor, Vector2.LEFT, 120)
	_check("the hall opens into the Library (walked to x %.1f)" % reached.x, reached.x < -8.0)
	_check("in the Library that wall fades (alpha %.2f)" % lib_walls["alpha"], float(lib_walls["alpha"]) < 0.3)
	manor.hero.global_position = Vector3(-5.0, 0.0, -1.5)  # between the Library and Chapel openings
	await process_frame
	reached = await _walk(manor, Vector2.LEFT, 60)
	_check("but the wall between the openings stops you (x %.1f)" % reached.x, reached.x > -6.7)
	manor.hero.global_position = Vector3(0.0, 0.0, 6.5)
	await process_frame
	reached = await _walk(manor, Vector2.RIGHT, 120)
	_check("the hall opens into the Servants' Quarters (walked to x %.1f)" % reached.x, reached.x > 8.0)
	var basin: Node3D
	for st in manor.stations:
		if st.get("room_id") == manor.Basin.ROOM_ID:
			basin = st
	manor.hero.global_position = basin.position + Vector3(0.0, 0.0, 1.2)
	await process_frame
	Input.action_press(&"interact")
	await process_frame
	await process_frame
	Input.action_release(&"interact")
	_check("interact at the Blood Basin opens the loadout screen", manor._loadout_menu.is_open())
	manor._loadout_menu._pick(0, "wave_of_blood")
	_check("picking the other slot's ability swaps them", manor.meta.loadout == ["wave_of_blood", "blood_plague"])
	manor._loadout_menu.close()
	await process_frame
	await process_frame
	manor.hero.global_position = Vector3(8.6, 0.0, 0.5)  # down the Crypt stairs
	await create_timer(1.5).timeout
	manor = current_scene
	_check("the Crypt stairs lead down to the Crypt", manor.area == "crypt" and manor.stations.size() == 1)
	manor.hero.global_position = Vector3(0.0, 0.0, 5.0)  # onto the way back up
	await create_timer(1.5).timeout
	manor = current_scene
	_check("the way back up returns to the hall", manor.area == "hall")
	_check("you arrive at the top of the Crypt stairs", manor.hero.global_position.distance_to(Vector3(4.5, 0, 0.5)) < 0.6)
	manor.hero.global_position = Vector3(-0.5, 0.0, -10.0)  # down the cellar stairs
	await create_timer(1.5).timeout
	_check("the cellar stairs start a run", current_scene != null and current_scene.name == "Slice")
	current_scene.menus._to_manor()
	await create_timer(0.8).timeout
	_check("the result screen leads back to the Manor", current_scene != null and current_scene.name == "Manor")

	_check("and you come back up the cellar stairs", current_scene.hero.global_position.z < -4.0)
	Engine.remove_meta(&"meta_tiers")
	print("manor sim: ", "ALL PASSED" if _fails == 0 else "%d FAILED" % _fails)
	quit(_fails)
