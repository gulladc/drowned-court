extends SceneTree
## Headless check that a finished run writes a line: godot --headless --path . --fixed-fps 60 -s tools/run_log_sim.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists("user://run_log.jsonl"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run_log.jsonl"))
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"  # the positions below assume an open floor
	root.add_child(slice)
	await create_timer(1.0).timeout
	slice.hero.take_damage(999.0, Vector3.ZERO, 0.0)
	await create_timer(0.5).timeout
	print("log: ", FileAccess.get_file_as_string("user://run_log.jsonl"))
	quit()
