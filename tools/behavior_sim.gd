extends SceneTree
## Headless behavior check: spawns pups, cultists and a Drowned Thing around a stationary hero and logs what they do.
##   godot --headless --path . --fixed-fps 60 -s tools/behavior_sim.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(0.5).timeout
	slice.hero.set_process(false)
	slice._wave_timer = 9999.0
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice.hero.global_position = Vector3(0.0, 0.0, 4.0)
	for i in 4:
		slice._spawn_enemy("cultist", Vector3(-6.0 + i, 0.0, -4.0))
	for i in 2:
		slice._spawn_enemy("tentacle_pup", Vector3(6.0, 0.0, -4.0 + i))
	var t := 0.0
	var pup_rushing := {}
	while t < 14.0:
		await create_timer(0.5).timeout
		t += 0.5
		slice.hero.health = slice.hero.max_health  # stay alive
		var line := "t=%4.1f " % t
		var engaged := 0
		for e in slice.enemies:
			var id: String = e.data["id"]
			var d := Vector2(e.global_position.x - slice.hero.global_position.x, e.global_position.z - slice.hero.global_position.z).length()
			if id == "cultist":
				if d < 3.5:
					engaged += 1
			line += "%s:%s%.1f " % [id.substr(0, 1), ["I", "C", "A", "R", "D"][e.state], d]
		print(line, " cultists_close=", engaged)
	quit()
