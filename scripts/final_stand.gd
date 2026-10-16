extends Node
## The Unmoored final stand: when sanity hits zero (once per run) the mind empties and a Hollow Self steps out of
## the hero. Everything else in the room is suspended, the hero is healed a little and hits harder, and the fight is
## one-on-one against a translucent, shadowed, larger copy. Win and the suspended enemies return, sanity comes back
## to `restore`, and the hero keeps a scar (a permanent sanity-loss penalty for the rest of the run). Lose and the run
## ends. Tuning lives in data/sanity.json ("final_stand") and data/enemies/hollow_self.json. See docs/SANITY.md.

const EnemyActor := preload("res://scripts/enemy.gd")
const Sfx := preload("res://scripts/sfx.gd")

var used := false  # one final stand per run
var active := false

var _world: Node3D
var _director: Node3D
var _cfg: Dictionary = {}
var _hollow: Node3D
var _suspended: Array[Node3D] = []
var _damage_boost := 1.0


func configure(p_world: Node3D, p_director: Node3D, cfg: Dictionary) -> void:
	_world = p_world
	_director = p_director
	_cfg = cfg


## True when an empty mind would start the final stand instead of ending the run.
func can_trigger() -> bool:
	return not used and not active and not _cfg.is_empty()


## Starts the encounter. Returns once the Hollow Self is in the room and the hero is free to act again.
func begin() -> void:
	used = true
	active = true
	_world.run_log.stand_started()
	var hero: Node3D = _world.hero
	hero.set_process(false)  # frozen through the intro
	_clear_threats()
	_suspend_enemies()
	var min_hp: float = float(_cfg["hero_min_health"]) * float(hero.max_health)
	if hero.health < min_hp:
		hero.health = min_hp
		_world.refresh_hp()
	_damage_boost = float(_cfg["hero_damage_mult"])
	_world.mods["damage"] = float(_world.mods["damage"]) * _damage_boost
	_director.show_banner("UNMOORED", "+%d%% damage" % roundi((_damage_boost - 1.0) * 100.0),
		"Something steps out of you.", Color(0.7, 0.45, 1.0), 3.4)
	_world.add_shake(1.0)
	Sfx.play(self, &"hurt", -2.0, 0.0)
	_world.slow_motion(0.3, 1.0)
	await _world.get_tree().create_timer(float(_cfg["intro"]), true, false, true).timeout
	if _world.is_hero_dead():
		return
	_spawn_hollow()
	hero.set_process(true)


func _clear_threats() -> void:
	for orb in _world.get_tree().get_nodes_in_group(&"orbs"):
		orb.queue_free()
	for hazard in _world.get_tree().get_nodes_in_group(&"hazards"):
		hazard.dismiss()


## Everything already in the room waits out of sight (and out of the room-clear count) until the stand is over.
func _suspend_enemies() -> void:
	for e: Node3D in _world.enemies:
		if e.state == EnemyActor.State.DEAD:
			continue
		e.visible = false
		e.process_mode = Node.PROCESS_MODE_DISABLED
		_suspended.append(e)
	for e in _suspended:
		_world.enemies.erase(e)


func _spawn_hollow() -> void:
	var hero: Node3D = _world.hero
	# Across the room from the hero, as far as the floor allows.
	var away: Vector3 = Vector3(-hero.global_position.x, 0.0, -hero.global_position.z)
	if away.length() < 2.0:
		away = Vector3(0.0, 0.0, -float(_cfg["spawn_distance"]))
	var pos: Vector3 = away.normalized() * float(_cfg["spawn_distance"])
	_hollow = _world.spawn_enemy_at(str(_cfg["enemy"]), pos)
	_hollow.died.connect(_on_hollow_died)
	_world.show_message("Your Hollow Self", 2.0)


func _on_hollow_died(_e: Node3D) -> void:
	active = false
	_world.run_log.stand_won()
	_world.mods["damage"] = float(_world.mods["damage"]) / _damage_boost
	for e in _suspended:
		if is_instance_valid(e) and e.state != EnemyActor.State.DEAD:
			e.visible = true
			e.process_mode = Node.PROCESS_MODE_INHERIT
			_world.enemies.append(e)
	_suspended.clear()
	var scar: Dictionary = _cfg["scar"]
	_world.add_scar(str(scar["name"]), {"sanity_loss": float(scar["sanity_loss"])})
	_director.sanity.restore(float(_cfg["restore"]))
	_director.show_banner("YOU TAKE YOURSELF BACK", "Sanity restored  -  %s" % str(scar["name"]),
		"Something stays behind.", Color(0.6, 1.0, 0.8), 3.0)
	_world.slow_motion(0.35, 0.8)
