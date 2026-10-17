extends SceneTree
## Visual check for Blood and the starter abilities. Needs a renderer (not --headless):
##   godot --path . -s tools/ability_shots.gd -- /tmp/ability
## Puts the hero among a few frozen enemies with full Blood, then saves: the HUD at rest, Blood Plague's aim lane
## (toward the Drowned Thing, then down-left), a clot in flight, an infected enemy, and Wave of Blood at full size.

var _out := "/tmp/ability"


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
	for e in slice.enemies:
		e.queue_free()
	slice.enemies.clear()
	slice._wave_timer = 9999.0
	slice.hero.global_position = Vector3(0.0, 0.0, 1.0)
	var near: Array[Vector3] = [Vector3(1.6, 0.0, 3.0), Vector3(-2.0, 0.0, 0.0), Vector3(0.5, 0.0, -1.2)]
	for p in near:
		slice.spawn_enemy_at("cultist", p)
	slice.spawn_enemy_at("drowned_thing", Vector3(7.0, 0.0, 1.0))
	await process_frame
	for e in slice.enemies:
		e.set_process(false)
	slice.abilities.blood.value = 55.0  # part-full globes show the liquid line
	slice.hero.health = 62.0
	slice.refresh_hp()
	await create_timer(0.3).timeout
	await _shot("hud")
	slice.abilities.blood.value = 100.0

	slice.aim_ability(0, Vector2.RIGHT)
	await _shot("plague_aim")
	slice.aim_ability(0, Vector2(-1.0, 0.6).normalized())
	await _shot("plague_aim_diag")
	slice.aim_ability(-1, Vector2.RIGHT)
	slice.use_ability(0, Vector2.RIGHT)  # Blood Plague toward the Drowned Thing
	await create_timer(0.15).timeout
	await _shot("plague_flight")
	await create_timer(0.45).timeout
	for e in slice.enemies:
		e.set_process(true)  # let the infected tint and the pulses show
	slice.hero._invuln = 9999.0
	await create_timer(0.6).timeout
	await _shot("plague_infected")

	slice.abilities.blood.value = 100.0
	slice.use_ability(1, Vector2.RIGHT)  # Wave of Blood
	await create_timer(0.1).timeout
	await _shot("wave")
	quit()
