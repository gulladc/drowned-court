extends SceneTree
## Screenshots of a run room (needs a renderer, not --headless), to judge room size and the following camera:
##   godot --path . -s tools/room_shots.gd -- /tmp/room [room index, default 1] [shape id from data/room_shapes.json]
## Enters the room, freezes its first wave where it spawned, then saves the view from the hero's start, the far
## corners and the middle, plus the default-size room 1 for comparison.

var _out := "/tmp/room"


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
	var args := OS.get_cmdline_user_args()
	var index := int(args[1]) if args.size() > 1 else 1
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	root.add_child(slice)
	await create_timer(0.5).timeout
	await _shot("default_room")
	slice.hero._invuln = 9999.0
	if args.size() > 2:
		slice.force_shape = args[2]
	slice._enter_room(index)
	slice._wave_timer = 0.0
	await create_timer(2.0).timeout  # the first wave spawns
	for e in slice.enemies:
		e.set_process(false)
	await _shot("start")
	var half: Vector2 = slice.room_size / 2.0
	var spots := {
		"north_west": Vector3(-half.x + 1.5, 0.0, -half.y + 1.5), "north_east": Vector3(half.x - 1.5, 0.0, -half.y + 1.5),
		"south_east": Vector3(half.x - 1.5, 0.0, half.y - 1.5), "middle": Vector3.ZERO}
	for key: String in spots:
		slice.hero.global_position = slice.shape.nearest(spots[key], 0.8)
		slice.cam.position = slice._camera_goal()
		await create_timer(0.4).timeout
		await _shot(key)
	quit()
