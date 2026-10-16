extends SceneTree
## Screenshots of the final stand (needs a renderer, see CLAUDE.md): -s tools/stand_shots.gd -- /tmp/stand

var _out := "/tmp/stand"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	_run.call_deferred()


func _shot(label: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, label])
	print("shot ", label)


func _run() -> void:
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	root.add_child(slice)
	await create_timer(0.6).timeout
	slice._wave_timer = 9999.0
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice.hero.global_position = Vector3(0.0, 0.0, 3.0)
	var d = slice.director
	d.sanity.lose(500.0)
	await create_timer(1.0).timeout
	await _shot("intro")
	await create_timer(2.6).timeout
	var hollow = null
	for e in slice.enemies:
		if e.data["id"] == "hollow_self":
			hollow = e
	hollow.global_position = Vector3(0.0, 0.0, 1.0)
	slice.hero.global_position = Vector3(-3.0, 0.0, 3.5)
	await _shot("fight_a")
	hollow._start_attack(Vector2(0.0, 1.0), 0)
	await create_timer(0.25).timeout
	await _shot("fight_slash")
	quit()
