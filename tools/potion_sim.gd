extends SceneTree
## Headless check that a dropped potion expires: godot --headless --path . --fixed-fps 60 -s tools/potion_sim.gd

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
	slice.hero.global_position = Vector3(10.0, 0.0, 10.0)
	slice._spawn_pickup(Vector3(-8.0, 0.0, -8.0))
	for wait in [5.0, 6.0, 2.0]:
		await create_timer(wait).timeout
		print("after ", snappedf(slice.time, 0.1), " s: potions on the floor = ", slice._pickups.size())
	quit()
