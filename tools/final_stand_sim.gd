extends SceneTree
## Headless check of the final stand flow: godot --headless --path . --fixed-fps 60 -s tools/final_stand_sim.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	slice._wave_timer = 0.0
	await create_timer(1.0).timeout
	var d = slice.director
	print("before: enemies=", slice.enemies.size(), " sanity=", d.sanity.value, " hp=", slice.hero.health)
	slice.hero.health = 30.0
	d.sanity.lose(500.0)
	print("emptied: value=", d.sanity.value, " active=", d.final_stand.active, " used=", d.final_stand.used,
		" enemies(in array)=", slice.enemies.size(), " dmg_mult=", slice.mods["damage"])
	await create_timer(3.0).timeout
	var hollow = null
	for e in slice.enemies:
		if e.data["id"] == "hollow_self":
			hollow = e
	print("after intro: hollow=", hollow != null, " enemies=", slice.enemies.size(), " hero hp=", slice.hero.health,
		" hero processing=", slice.hero.is_processing())
	if hollow != null:
		print("hollow pos=", hollow.global_position, " hero pos=", slice.hero.global_position, " hp=", hollow.hp)
		await create_timer(4.0).timeout
		print("hollow state after 4s=", hollow.state, " dist=", hollow.global_position.distance_to(slice.hero.global_position))
		hollow.take_damage(9999.0, Vector2.RIGHT, 0.0)
	await create_timer(1.0).timeout
	print("won: active=", d.final_stand.active, " sanity=", d.sanity.value, " enemies=", slice.enemies.size(),
		" scars=", slice.scars, " sanity_loss mult=", slice.mods["sanity_loss"], " dmg_mult=", slice.mods["damage"])
	d.sanity.lose(500.0)
	await create_timer(2.0).timeout
	print("second empty: hero_dead=", slice.is_hero_dead(), " active=", d.final_stand.active)
	quit()
