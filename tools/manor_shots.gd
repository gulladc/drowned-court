extends SceneTree
## Screenshots of the Manor hub (needs a renderer, see CLAUDE.md): -s tools/manor_shots.gd -- /tmp/manor

var _out := "/tmp/manor"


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


func _scene(area: String) -> Node3D:
	Engine.set_meta(&"manor_area", area)
	var manor: Node3D = (load("res://scenes/manor.tscn") as PackedScene).instantiate()
	root.add_child(manor)
	manor.meta.coin = 135
	manor.meta.runs = 4
	manor.meta.wins = 1
	manor.meta.best_room = 5
	manor._refresh_hud()
	await create_timer(1.5).timeout
	return manor


## One area per run (a second scene in the same process rendered black): -- /tmp/manor AREA
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var area: String = args[1] if args.size() > 1 else "hall"
	Engine.set_meta(&"meta_tiers", {"library": 1, "chapel": 0, "crypt": 3})
	var manor: Node3D = await _scene(area)
	await _shot(area)
	if area == "hall":
		manor.hero.global_position = Vector3(-5.2, 0.0, -3.4)
		await create_timer(0.6).timeout
		await _shot("hall_near_library")
		manor.hero.global_position = Vector3(6.2, 0.0, -3.4)
		await create_timer(0.6).timeout
		await _shot("hall_near_cellar")
	else:
		manor._menu.open(manor.meta.room_def(area), manor.meta)
		await create_timer(0.4).timeout
		await _shot("menu_" + area)
		if area == "training_yard":  # the Blood Basin's loadout screen
			manor._menu.close()
			await create_timer(0.2).timeout
			manor._loadout_menu.open(manor.meta)
			await create_timer(0.4).timeout
			await _shot("loadout")
	quit()
