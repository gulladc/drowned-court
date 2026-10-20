extends SceneTree
## Headless check of the Matriarch's lane stare: standing still costs sanity, stepping out of the lane after it locks
## does not.  godot --headless --path . --fixed-fps 60 -s tools/lane_sim.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	slice._wave_timer = 9999.0
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice.hero.set_process(false)
	for dodge in [false, true]:
		slice.hero.global_position = Vector3(0.0, 0.0, 6.0)
		var boss = slice.spawn_enemy_at("drowned_matriarch", Vector3(0.0, 0.0, -6.0))
		boss.set_process(false)
		var before: float = slice.director.sanity.value
		slice.director._on_enemy_phase(0, boss)
		var t := 0.0
		var stepped := false
		while t < 2.6:
			await create_timer(0.05).timeout
			t += 0.05
			var st: Dictionary = slice.director._stares.get(boss, {})
			if dodge and not stepped and bool(st.get("lane_locked", false)):
				slice.hero.global_position = Vector3(3.0, 0.0, 6.0)
				stepped = true
		print("dodge=", dodge, " stepped=", stepped, " sanity ", snappedf(before, 0.1), " -> ",
			snappedf(slice.director.sanity.value, 0.1))
		boss.queue_free()
		slice.enemies.erase(boss)
		slice.director._stares.clear()
		slice.director.sanity.value = before
	quit()
