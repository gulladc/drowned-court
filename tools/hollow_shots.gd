extends SceneTree
## Screenshots of the Hollow Self's moves (needs a renderer, see CLAUDE.md): -s tools/hollow_shots.gd -- /tmp/hollow

var _out := "/tmp/hollow"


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
	var h = slice.spawn_enemy_at("hollow_self", Vector3(-4.0, 0.0, 0.0))
	slice.hero.global_position = Vector3(3.0, 0.0, 0.0)
	await create_timer(0.5).timeout
	h.state = 1
	h._start_attack(Vector2(1.0, 0.0), 2)  # blink strike
	await create_timer(0.3).timeout
	await _shot("blink_telegraph_a")
	var b = h._moves._beam
	print("beam vis=", b.visible, " pos=", b.global_position, " t=", h._state_t, " floor=", b._floor.global_position,
		" size=", (b._floor.mesh as QuadMesh).size)
	await create_timer(0.2).timeout
	await _shot("blink_telegraph")
	await create_timer(0.35).timeout
	await _shot("blink_after")
	await create_timer(1.2).timeout
	h.global_position = Vector3(-4.0, 0.0, 0.0)
	h.state = 1
	h._start_attack(Vector2(1.0, 0.0), 3)  # wave
	await create_timer(0.72).timeout
	await _shot("wave")
	await create_timer(2.0).timeout
	h.state = 1
	h._start_attack(Vector2(1.0, 0.0), 4)  # echoes
	await create_timer(0.5).timeout
	await _shot("echoes_early")
	await create_timer(0.8).timeout
	await _shot("echoes")
	quit()
