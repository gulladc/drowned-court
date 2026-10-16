extends Node3D
## Everything the sanity system does in the scene, kept out of slice.gd: the rules object, threshold banner and slow
## motion, the hero's aura, screen distortion and mood shifts, Witness stares and orbs, the Cantor's song,
## shrines, hallucinations. slice.gd owns the run and the HUD and calls in here; see docs/SANITY.md.
##
## Hooks the slice calls: setup, attach_hero, build_banner, update_always (every frame), update_active (while the
## hero is alive and not transitioning), build_shrine / clear_room (per room), on_enemy_spawned, note_hit,
## on_player_hurt, hit_color / hit_font_size, state_color. Scripts that report back (the orb, the Cantor's song)
## call on_sanity_orb_hit, on_song_pulse, on_song_interrupted and note_song_pressure.

const SanityRules := preload("res://scripts/sanity.gd")
const MadnessFx := preload("res://scripts/madness_fx.gd")
const SanityAura := preload("res://scripts/sanity_aura.gd")
const GazeBeam := preload("res://scripts/gaze_beam.gd")
const SanityOrb := preload("res://scripts/sanity_orb.gd")
const CantorSong := preload("res://scripts/cantor_song.gd")
const FinalStand := preload("res://scripts/final_stand.gd")
const EnemyActor := preload("res://scripts/enemy.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const LANE_HERO_RADIUS := 0.4  # the hero's half-width when testing a lane stare

var sanity: SanityRules
var final_stand: FinalStand
var hero: Node3D
var lie_left := 0.0  # the slice shows lie_text on the health readout while this is above zero
var lie_text := ""

var world: Node3D  # the slice
var _fx: CanvasLayer
var _aura: Node3D
var _banner: Control
var _banner_title: Label
var _banner_effects: Label
var _banner_flavor: Label
var _banner_tween: Tween
var _seen_states: Dictionary = {}
var _prev_state_min := 70.0
var _madness_vis := 0.0  # sanity's look, eased so a big loss washes in instead of snapping
var _gaze_pulse := 0.0
var _gaze_beams: Dictionary = {}  # Witness -> its beam
var _stares: Dictionary = {}  # Witness -> {charge, cool, armed}
var _phantoms: Array[Node3D] = []
var _phantom_timer := 8.0
var _lie_timer := 8.0
var _shrines: Array[Dictionary] = []


func setup(p_world: Node3D, max_sanity: float) -> void:
	world = p_world
	sanity = SanityRules.new(max_sanity)
	sanity.state_changed.connect(_on_sanity_state)
	sanity.emptied.connect(world.on_unmoored)
	final_stand = FinalStand.new()
	add_child(final_stand)
	final_stand.configure(world, self, sanity.cfg.get("final_stand", {}))
	_fx = MadnessFx.new()
	add_child(_fx)


func attach_hero(p_hero: Node3D) -> void:
	hero = p_hero
	_aura = SanityAura.new()
	hero.add_child(_aura)


## Builds the threshold banner (state name, effects, flavour) on the HUD layer.
func build_banner(layer: CanvasLayer) -> void:
	_banner = VBoxContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-320.0, 190.0)
	_banner.size = Vector2(640.0, 120.0)
	_banner.modulate.a = 0.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_banner)
	_banner_title = _banner_label(40)
	_banner_effects = _banner_label(20)
	_banner_flavor = _banner_label(18)
	_banner_flavor.modulate = Color(1.0, 1.0, 1.0, 0.75)


func _banner_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_banner.add_child(label)
	return label


## Per-frame work that only runs while the hero is alive and no room change is under way. (update_always, below, runs
## every frame.)
func update_active(delta: float) -> void:
	_update_gaze(delta)
	_update_shrines(delta)
	_update_hallucinations(delta)


## A new enemy appeared: attach its song if it channels, and watch its phases (the boss's stare arms on them).
func on_enemy_spawned(e: Node3D, def: Dictionary) -> void:
	if def.has("channel"):  # a channeller sings from the moment it appears (see cantor_song.gd)
		var song := CantorSong.new()
		song.configure(world, e, hero, def["channel"])
		e.add_child(song)
		e.set_meta("song", song)
	e.phase_entered.connect(_on_enemy_phase.bind(e))


## The hero landed `dmg` on enemy `e`: a channelling enemy may have its song broken by it.
func note_hit(e: Node3D, dmg: float) -> void:
	if e.has_meta("song") and is_instance_valid(e.get_meta("song")):
		(e.get_meta("song") as Node).note_damage(dmg)


## The hero was struck: it breaks a shrine rite in progress.
func on_player_hurt() -> void:
	for shrine in _shrines:
		shrine["progress"] = 0.0


## Colour and size of the hero's damage numbers: tinted and larger while a sanity bonus is active.
func hit_color() -> Color:
	var base := Color(1.0, 0.9, 0.5)
	return base.lerp(state_color(sanity.state), 0.65) if sanity.damage_mult() > 1.0 else base


func hit_font_size() -> int:
	return 68 if sanity.damage_mult() > 1.0 else 56


func _on_sanity_state(state: Dictionary) -> void:
	world.apply_mods()
	_gaze_pulse = 1.0
	var rising := float(state["min"]) > _prev_state_min
	_prev_state_min = float(state["min"])
	_aura.set_state(state_color(state), float(state.get("aura", 0.0)))
	_show_threshold(state, rising)


func state_color(state: Dictionary) -> Color:
	var c: Array = state.get("color", [0.65, 0.35, 0.85])
	return Color(float(c[0]), float(c[1]), float(c[2]))


func _effects_text(state: Dictionary) -> String:
	var parts: Array[String] = []
	var dmg := float(state.get("damage", 1.0))
	if dmg > 1.0:
		parts.append("+%d%% damage" % roundi((dmg - 1.0) * 100.0))
	var spd := float(state.get("move_speed", 1.0))
	if spd > 1.0:
		parts.append("+%d%% speed" % roundi((spd - 1.0) * 100.0))
	var note := str(state.get("note", ""))
	if note != "":
		parts.append(note)
	return "  -  ".join(parts)


## The threshold moment: a short slow-motion beat (input stays live) and a banner with the state, what it grants
## and a line of flavour. Longer the first time each state is reached in a run.
func _show_threshold(state: Dictionary, rising: bool) -> void:
	var cfg: Dictionary = sanity.cfg["threshold"]
	var first := not _seen_states.has(str(state["id"]))
	_seen_states[str(state["id"])] = true
	var color := state_color(state)
	_banner_title.text = str(state["label"]).to_upper()
	_banner_title.add_theme_color_override("font_color", color)
	_banner_effects.text = _effects_text(state)
	_banner_effects.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.4))
	_banner_flavor.text = str(state["flavor_rise"]) if rising and state.has("flavor_rise") else str(state["flavor"])
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(float(cfg["hold_first"]) if first else float(cfg["hold"]))
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.7)
	world.slow_motion(
		float(cfg["slow_scale"]), float(cfg["slow_seconds_first"]) if first else float(cfg["slow_seconds"]))


## A one-off banner (title, effects line, flavour) in the same style as the threshold moments.
func show_banner(title: String, effects: String, flavor: String, color: Color, hold: float) -> void:
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_effects.text = effects
	_banner_effects.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.4))
	_banner_flavor.text = flavor
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.7)


## Eases the screen toward sanity's look (fog, grade, vignette, distortion). Runs every frame.
func update_always(delta: float) -> void:
	var pres: Dictionary = sanity.cfg["presentation"]
	# During the final stand the screen stays readable: the fight itself is the horror.
	var look := minf(sanity.madness(), 0.65) if final_stand.active else sanity.madness()
	_madness_vis = move_toward(_madness_vis, look, delta * float(pres["smoothing"]))
	world.atmo.set_madness(world.env, _madness_vis, pres)
	var vignette_mat := world.vignette.material as ShaderMaterial
	vignette_mat.set_shader_parameter("strength", world.atmo.vignette_for(_madness_vis, pres))
	_gaze_pulse = move_toward(_gaze_pulse, 0.0, delta * 1.5)
	var base := clampf((_madness_vis - 0.25) / 0.75, 0.0, 1.0) * float(pres["distortion"])
	_fx.set_intensity(clampf(base + _gaze_pulse * 0.3, 0.0, 1.0), _gaze_pulse)


## Witnesses (enemies with a "gaze" block) stare in bursts. In range with a clear line to the hero, the eye charges
## (the beam thickens and the screen warps harder), then the stare lands as a chunk of sanity loss, followed by a
## cooldown. Breaking the line (a pillar, distance) bleeds the charge off, so it can be dodged like any telegraph.
## "trigger": "los" charges whenever it can see you; "phase" waits until the boss enters a new phase.
## "mode": "beam" (default) is a hitscan stare, only a pillar stops it; "projectile" releases a dodgeable orb; "lane"
## (the Matriarch) tracks you, locks a wide lane for the last `lock` fraction of the charge, then hits only if you are
## still standing in it, so a sidestep or dash dodges it.
func _update_gaze(delta: float) -> void:
	for key in _gaze_beams.keys():
		if not is_instance_valid(key):
			(_gaze_beams[key] as Node).queue_free()
			_gaze_beams.erase(key)
			_stares.erase(key)
		else:
			(_gaze_beams[key] as Node3D).visible = false
	for e in world.enemies:
		if e.state == EnemyActor.State.DEAD or not e.data.has("gaze"):
			continue
		var gaze: Dictionary = e.data["gaze"]
		if not _stares.has(e):
			_stares[e] = {"charge": 0.0, "cool": 0.0, "armed": str(gaze.get("trigger", "los")) == "los"}
		var st: Dictionary = _stares[e]
		st["cool"] = maxf(float(st["cool"]) - delta, 0.0)
		var flat: Vector3 = hero.global_position - e.global_position
		var sees := (
			Vector2(flat.x, flat.z).length() <= float(gaze["range"])
			and not _blocked_by_pillar(e.global_position, hero.global_position))
		var need := float(gaze["charge"])
		if sees and bool(st["armed"]) and float(st["cool"]) <= 0.0:
			st["charge"] = float(st["charge"]) + delta
		else:
			st["charge"] = maxf(float(st["charge"]) - delta * 2.0, 0.0)
		var frac := clampf(float(st["charge"]) / need, 0.0, 1.0)
		var mode := str(gaze.get("mode", "beam"))
		e.anim_override = &"attack" if frac > 0.0 and mode == "projectile" else &""
		if frac <= 0.0:
			st["warned"] = false
		elif not bool(st.get("warned", false)):
			st["warned"] = true
			if str(gaze.get("mode", "beam")) != "projectile":
				Sfx.play(self, &"wave", -4.0)  # an audible cue as the line-of-sight stare begins to charge
		var projectile := mode == "projectile"
		var lane := mode == "lane"
		var aimed := projectile or lane
		st["lane_locked"] = lane and frac >= float(gaze.get("lock", 0.6)) and frac < 1.0
		if aimed and frac < float(gaze.get("lock", 0.7)):
			var aim: Vector3 = hero.global_position - e.global_position
			st["aim"] = Vector3(aim.x, 0.0, aim.z).normalized()  # tracks you, then locks for the last moments
		if frac > 0.0:
			_gaze_pulse = maxf(_gaze_pulse, (0.3 if projectile else 0.6) * frac)
			if aimed:
				var eye: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
				_show_beam(e, gaze, frac, eye + (st["aim"] as Vector3) * float(gaze["range"]))
			else:
				_show_beam(e, gaze, frac, Vector3.INF)
		if float(st["charge"]) >= need:
			if projectile:
				_launch_orb(e, gaze, st)
			elif lane:
				_fire_lane(e, gaze, st)
			else:
				_fire_stare(gaze, st)


## `aim_to` is the far end of an aim line (projectile mode, a dashed floor line that turns solid once the aim locks);
## Vector3.INF draws the line-of-sight beam to the hero with a contracting ring on the floor around them.
func _show_beam(e: Node3D, gaze: Dictionary, frac: float, aim_to: Vector3) -> void:
	var projectile := aim_to.is_finite()
	if not _gaze_beams.has(e):
		var c: Array = gaze.get("color", [0.45, 0.95, 0.7])
		var made := GazeBeam.new()
		add_child(made)
		made.setup(Color(float(c[0]), float(c[1]), float(c[2])), projectile)
		_gaze_beams[e] = made
	var beam: GazeBeam = _gaze_beams[e]
	var from: Vector3 = e.global_position + Vector3(0.0, 1.3, 0.0)
	var to: Vector3 = hero.global_position + Vector3(0.0, 1.0, 0.0)
	var locked := frac >= 0.8
	if projectile:
		from = e.global_position
		to = aim_to
		locked = frac >= float(gaze.get("lock", 0.7))
	beam.update_line(from, to, frac, locked, hero.global_position)


func _fire_stare(gaze: Dictionary, st: Dictionary) -> void:
	st["charge"] = 0.0
	st["cool"] = float(gaze["cooldown"])
	if str(gaze.get("trigger", "los")) == "phase":
		st["armed"] = false
	_apply_stare(float(gaze["burst"]))


## A lane stare lands: it costs sanity only if the hero is still inside the locked lane.
func _fire_lane(e: Node3D, gaze: Dictionary, st: Dictionary) -> void:
	st["charge"] = 0.0
	st["cool"] = float(gaze["cooldown"])
	if str(gaze.get("trigger", "los")) == "phase":
		st["armed"] = false
	st["lane_locked"] = false
	var aim: Vector3 = st["aim"]
	var rel: Vector3 = hero.global_position - e.global_position
	var along := rel.x * aim.x + rel.z * aim.z
	var side := absf(rel.x * aim.z - rel.z * aim.x)
	if along > 0.0 and side <= float(gaze.get("width_max", 1.6)) * 0.5 + LANE_HERO_RADIUS:
		_apply_stare(float(gaze["burst"]))  # a dodge needs no message: the lane simply goes dark


## Releases the charged orb along the locked aim line (projectile-mode Witnesses).
func _launch_orb(e: Node3D, gaze: Dictionary, st: Dictionary) -> void:
	st["charge"] = 0.0
	st["cool"] = float(gaze["cooldown"])
	var aim: Vector3 = st["aim"]
	var c: Array = gaze.get("color", [0.45, 0.95, 0.7])
	var orb := SanityOrb.new()
	orb.configure(
		world, hero, aim, float(gaze["speed"]), float(gaze["radius"]), float(gaze["burst"]),
		float(gaze["lifetime"]), Color(float(c[0]), float(c[1]), float(c[2])),
		float(gaze.get("turn", 0.0)), float(gaze.get("home_time", 0.0)))
	add_child(orb)
	orb.global_position = e.global_position + Vector3(0.0, 1.0, 0.0) + aim * 0.8
	Sfx.play(self, &"hit", -8.0)


## The Cantor's pulse reached the hero (cover does nothing against a song).
func on_song_pulse(burst: float) -> void:
	if not world.is_hero_dead():
		_apply_stare(burst)


func on_song_interrupted() -> void:
	world.show_message("The song falters", 1.6)


## A building pulse nudges the screen distortion up a little as it counts down.
func note_song_pressure(frac: float) -> void:
	_gaze_pulse = maxf(_gaze_pulse, 0.4 * frac)


## A Witness's melee hit connected: it costs sanity on top of the health damage.
func on_witness_melee(amount: float) -> void:
	var lost := sanity.lose(amount)
	_gaze_pulse = 1.0
	world.spawn_damage_label(hero.global_position + Vector3(0.0, 1.9, 0.0), int(lost), Color(0.6, 1.0, 0.8))


## Called by an orb that reached the hero.
func on_sanity_orb_hit(burst: float) -> void:
	_apply_stare(burst)


func _apply_stare(burst: float) -> void:
	var lost := sanity.lose(burst)
	_gaze_pulse = 1.0
	Sfx.play(self, &"hurt", -4.0)
	world.add_shake(0.5)
	world.spawn_damage_label(hero.global_position + Vector3(0.0, 1.4, 0.0), int(lost), Color(0.6, 1.0, 0.8))


## A boss entering a new phase arms any "phase"-triggered stare it has.
func _on_enemy_phase(_index: int, e: Node3D) -> void:
	if _stares.has(e):
		(_stares[e] as Dictionary)["armed"] = true
	elif e.data.has("gaze"):
		_stares[e] = {"charge": 0.0, "cool": 0.0, "armed": true}


## True when a pillar stands between two points (a flat, top-down line test).
func _blocked_by_pillar(a: Vector3, b: Vector3) -> bool:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len2 := maxf(ab.length_squared(), 0.0001)
	for p in world.pillars:
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var t := clampf(ap.dot(ab) / len2, 0.0, 1.0)
		if (ap - ab * t).length() < world.PILLAR_RADIUS:
			return true
	return false


## Fraying and below: harmless phantom enemies drift in and out, and the health readout sometimes lies.
func _update_hallucinations(delta: float) -> void:
	var vanish := float(sanity.cfg["phantoms"]["vanish_distance"])
	for i in range(_phantoms.size() - 1, -1, -1):
		var ph := _phantoms[i]
		if not is_instance_valid(ph):
			_phantoms.remove_at(i)
			continue
		ph.position += (ph.get_meta("vel") as Vector3) * delta
		var d := ph.global_position - hero.global_position
		if Vector2(d.x, d.z).length() < vanish:
			ph.queue_free()  # a phantom pops when the hero gets close
			_phantoms.remove_at(i)
	if sanity.has_flag("phantoms"):
		_phantom_timer -= delta
		if _phantom_timer <= 0.0:
			var gap: Array = sanity.cfg["phantoms"]["interval"]
			_phantom_timer = randf_range(float(gap[0]), float(gap[1]))
			_spawn_phantom()
	if lie_left > 0.0:
		lie_left -= delta
		if lie_left <= 0.0:
			world.refresh_hp()
	elif sanity.has_flag("ui_lies"):
		_lie_timer -= delta
		if _lie_timer <= 0.0:
			var lies: Dictionary = sanity.cfg["ui_lies"]
			var every: Array = lies["interval"]
			_lie_timer = randf_range(float(every[0]), float(every[1]))
			lie_left = float(lies["duration"])
			var fake := randi_range(maxi(int(hero.max_health * 0.1), 1), int(hero.max_health))
			lie_text = "%d / %d" % [fake, int(hero.max_health)]
			world.set_hp_fill_fraction(float(fake) / hero.max_health)


func _spawn_phantom() -> void:
	var ids: Array[String] = []
	for id: String in world.enemy_defs:
		if not bool(world.enemy_defs[id].get("boss", false)):
			ids.append(id)
	if ids.is_empty():
		return
	var def: Dictionary = world.enemy_defs[ids.pick_random()]
	var cfg: Dictionary = sanity.cfg["phantoms"]
	var pos: Vector3 = world.random_floor_point(1.5)
	for attempt in 10:
		if Vector2(pos.x - hero.position.x, pos.z - hero.position.z).length() > 5.0:
			break
		pos = world.random_floor_point(1.5)
	var sprite := SpriteFactory.make_animated(str(def["sheet"]))
	var root := SpriteFactory.stand_sprite(sprite, int(sprite.get_meta("frame_h")), false)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED  # so the fade can be smooth
	sprite.modulate = Color(0.7, 1.0, 0.85, 0.0)
	root.scale = Vector3.ONE * float(def.get("scale", 1.0))
	root.position = pos
	root.set_meta("vel", Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4)))
	add_child(root)
	var life: Array = cfg["lifetime"]
	var tween := root.create_tween()  # bound to the phantom, so it dies with it
	tween.tween_property(sprite, "modulate:a", float(cfg["alpha"]), 0.8)
	tween.tween_interval(randf_range(float(life[0]), float(life[1])))
	tween.tween_property(sprite, "modulate:a", 0.0, 0.8)
	tween.tween_callback(root.queue_free)
	_phantoms.append(root)


## A candle shrine: stand beside it for a moment to steady your mind. A hit breaks the rite. One use.
func build_shrine(pos: Array) -> void:
	var root := Node3D.new()
	root.position = Vector3(float(pos[0]), 0.0, float(pos[1]))
	add_child(root)
	var candle_tex := load("res://assets/props/candle.png") as Texture2D
	for off: Vector2 in [Vector2(-0.4, 0.0), Vector2(0.4, 0.1), Vector2(0.0, -0.3)]:
		var s := Sprite3D.new()
		s.texture = candle_tex
		var candle := SpriteFactory.stand_sprite(s, candle_tex.get_height(), false)
		candle.position = Vector3(off.x, 0.0, off.y)
		root.add_child(candle)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, 0.2)
	light.light_color = Color(0.75, 0.95, 0.85)  # paler and cooler than the room's candles
	var base: float = world.atmo.style_candle(light)
	root.add_child(light)
	var label := Label3D.new()
	label.text = "Shrine"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.012
	label.font_size = 40
	label.outline_size = 10
	label.modulate = Color(0.8, 1.0, 0.9)
	label.position = Vector3(0.0, 2.1, 0.0)
	root.add_child(label)
	_shrines.append({"node": root, "light": light, "label": label, "base": base, "progress": 0.0, "used": false})


func _update_shrines(delta: float) -> void:
	var need := float(sanity.cfg["shrine_time"])
	for shrine in _shrines:
		if bool(shrine["used"]):
			continue
		var node: Node3D = shrine["node"]
		var d := hero.global_position - node.global_position
		var near := Vector2(d.x, d.z).length() < 1.4
		var p := float(shrine["progress"])
		p = p + delta if near else maxf(p - delta * 2.0, 0.0)
		shrine["progress"] = p
		var light: OmniLight3D = shrine["light"]
		var label: Label3D = shrine["label"]
		light.light_energy = float(shrine["base"]) * (1.0 + 1.5 * p / need)
		label.text = "Resting..." if p > 0.0 else "Shrine"
		if p >= need:
			shrine["used"] = true
			sanity.restore(float(sanity.cfg["shrine_restore"]))
			light.light_energy = float(shrine["base"]) * 0.25
			label.visible = false
			Sfx.play(self, &"ui")
			world.show_message("The candles steady your mind", 1.8)


func clear_room() -> void:
	for shrine in _shrines:
		(shrine["node"] as Node3D).queue_free()
	_shrines.clear()
	for ph in _phantoms:
		if is_instance_valid(ph):
			ph.queue_free()
	_phantoms.clear()
	for orb in get_tree().get_nodes_in_group(&"orbs"):
		orb.queue_free()
	for beam in _gaze_beams.values():
		(beam as Node).queue_free()
	_gaze_beams.clear()
	_stares.clear()
