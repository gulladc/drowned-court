extends SceneTree
## Headless run of each Hollow Self move: godot --headless --path . --fixed-fps 60 -s tools/hollow_moves_sim.gd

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
	slice.hero.global_position = Vector3(0.0, 0.0, 3.0)
	var h = slice.spawn_enemy_at("hollow_self", Vector3(0.0, 0.0, -2.5))
	h.set_process(false)
	var names := ["Hollow Slash", "Hollow Pulse", "Blink strike", "Crescent wave", "Echoes"]
	for i in 5:
		slice.hero.health = slice.hero.max_health
		slice.hero._invuln = 0.0
		slice.hero._knock = Vector2.ZERO
		slice.hero.global_position = Vector3(0.0, 0.0, 3.0)
		h.global_position = Vector3(0.0, 0.0, -2.5)
		h.state = 1
		h.set_process(true)
		h._start_attack(Vector2(0.0, 1.0), i)
		await create_timer(4.0 if i == 4 else 2.2).timeout
		print(names[i], ": hero hp=", slice.hero.health, " hollow pos=", h.global_position,
			" ghosts=", root.get_tree().get_nodes_in_group(&"hazards").size())
		h.state = 1
		await create_timer(1.0).timeout
		for hz in root.get_tree().get_nodes_in_group(&"hazards"):
			hz.dismiss()
	quit()
