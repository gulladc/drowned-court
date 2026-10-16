extends SceneTree
## Visual check for the Witness stares. Run with a renderer (see CLAUDE.md "Rendering check"):
##   godot --path . -s tools/gaze_shots.gd -- /tmp/gaze
## Drops a frozen Matriarch (boss room) and a frozen Pale Watcher in front of the hero, forces their stares,
## and saves screenshots at several charge levels.

var _out := "/tmp/gaze"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	_run.call_deferred()


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, name])
	print("shot ", name)


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	root.add_child(slice)
	await create_timer(0.6).timeout
	slice.hero.set_process(false)
	slice._enter_room(slice.run_order.find("boss"))
	await create_timer(0.5).timeout
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice._wave_timer = 9999.0
	slice.hero.global_position = Vector3(0.0, 0.0, 3.0)
	slice._spawn_enemy("drowned_matriarch", Vector3(0.0, 0.0, -5.0))
	slice._spawn_enemy("pale_watcher", Vector3(-6.0, 0.0, -1.0))
	await process_frame
	for e in slice.enemies:
		e.set_process(false)
		e.set_physics_process(false)
		e.global_position.y = 0.0
	slice.sanity.set_deferred("value", 100.0)
	await process_frame
	var d = slice.director
	for e in slice.enemies:
		if d._stares.has(e):
			d._stares[e]["armed"] = true
		else:
			d._stares[e] = {"charge": 0.0, "cool": 0.0, "armed": true}
	# Hold the charge at fixed fractions and shoot each.
	for frac in [0.25, 0.6, 0.9]:
		for e in slice.enemies:
			var g: Dictionary = e.data["gaze"]
			if d._stares.has(e):
				d._stares[e]["charge"] = float(g["charge"]) * frac
				d._stares[e]["cool"] = 0.0
		d.sanity.value = 100.0
		await _shot("charge_%d" % int(frac * 100))
	quit()
