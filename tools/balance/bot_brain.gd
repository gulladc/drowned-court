extends Node
## The bot's per-frame decisions (see bot.gd). Perfect information, limited by `skill`: the chance it reacts to each
## telegraphed attack or hazard. It fights in melee range, dashes through attacks just before they land, steps away
## from hazards, grabs potions when hurt, and walks to the door when the room is clear. Unless run with
## abilities=off it also casts: Wave of Blood when crowded, Blood Plague down a line of enemies or at a distant
## Witness or boss (see _plan_cast). Blood Plague is a quick tap: pressed, then released two frames later, aim held.

var bot: SceneTree
var _pressed := {}
var _cast_aim := Vector2.ZERO  # set by _plan_cast when this frame's cast needs a particular aim
var _held_aim := Vector2.ZERO  # Blood Plague fires on release: keep its aim until the button is up
var _held_frames := 0
var _rolled := {}
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _unstick := 0.0
var _unstick_dir := Vector2.ZERO
var _retreat := false
var _steer_sign := 1.0  # which way it last turned to get round a pit or masonry; kept so it does not dither


func _process(delta: float) -> void:
	var slice: Node3D = bot.slice
	bot.tick(delta)
	_release_held()
	var hero: Node3D = slice.hero
	if hero.state == 3 or slice.is_hero_dead():
		_set_move(Vector2.ZERO)
		return
	var hpos := Vector2(hero.global_position.x, hero.global_position.z)
	var move := Vector2.ZERO
	var aim := Vector2.ZERO
	var living: Array = []
	for e in slice.enemies:
		if is_instance_valid(e) and e.state != 4 and e.visible:
			living.append(e)
	var target: Node3D = null
	var best := INF
	for e: Node3D in living:
		var d := hpos.distance_to(Vector2(e.global_position.x, e.global_position.z))
		if d < best:
			best = d
			target = e
	var reach: float = float(hero.stats["attack"]["range"]) * float(slice.mods["attack_range"])
	var hp_frac: float = hero.health / hero.max_health
	if hp_frac < 0.3:
		_retreat = true
	elif hp_frac > 0.5:
		_retreat = false
	var casting := true
	if _held_frames > 0:  # a Blood Plague is still held: keep aiming it, cast nothing else
		_held_frames -= 1
		_cast_aim = _held_aim
	else:
		casting = _plan_cast(slice, hero, hpos, living, reach)
	if target != null:
		var tpos := Vector2(target.global_position.x, target.global_position.z)
		var to := tpos - hpos
		aim = to.normalized()
		if best > reach * 0.8:
			move = to.normalized()
		elif _retreat and hero.health < hero.max_health * 0.3:
			move = -to.normalized()
		# strike when it is in the arc (not on a frame that casts: the swing would swallow the cast's "just pressed")
		if best < reach + target.radius * 0.5 and hero.state == 0 and not casting:
			_tap(&"attack")
	if casting and _cast_aim != Vector2.ZERO:
		aim = _cast_aim
	elif slice.get("_door_open") and not slice.get("_transitioning"):
		var door: Node3D = slice.get("_door")
		var dv := Vector2(door.global_position.x - hpos.x, door.global_position.z - hpos.y)
		move = dv.normalized()
	# potions when hurt and nothing is close
	if hp_frac < 0.7 and (target == null or best > 3.0):
		for orb: Node3D in slice.get("_pickups"):
			if is_instance_valid(orb):
				move = (Vector2(orb.global_position.x, orb.global_position.z) - hpos).normalized()
				break
	# hazards: step away (and dash through anything about to land) when the roll says the bot notices them
	var flee := Vector2.ZERO
	var want_dash := false
	for h in get_tree().get_nodes_in_group(&"hazards"):
		if not is_instance_valid(h) or not (h is Node3D):
			continue
		var hv := hpos - Vector2(h.global_position.x, h.global_position.z)
		if hv.length() < 2.4:
			var id: int = h.get_instance_id()
			if not _rolled.has(id):
				_rolled[id] = randf() < bot.skill()
			if _rolled[id]:
				flee += hv.normalized() * (2.4 - hv.length())
				if hv.length() < 1.3:
					want_dash = true
	if flee.length() > 0.01:
		move = (move * 0.3 + flee.normalized()).normalized()
	# a locked stare lane (the Matriarch): when the roll says the bot notices, step out of it sideways
	var lane_move := _lane_dodge(slice, hpos)
	if lane_move != Vector2.ZERO:
		move = lane_move
	# telegraphed enemy attacks: dash just before they land
	for e: Node3D in living:
		if e.state != 2:
			_rolled.erase(e.get_instance_id())
			continue
		var atk: Dictionary = e._atk
		var kind := str(atk.get("type", "melee"))
		var id2: int = e.get_instance_id()
		if not _rolled.has(id2):
			_rolled[id2] = randf() < bot.skill()
		if not _rolled[id2] or kind == "seals" or kind == "wave" or kind == "echoes":
			continue
		var d2 := hpos.distance_to(Vector2(e.global_position.x, e.global_position.z))
		var rng: float = float(atk.get("distance", atk.get("range", 3.0))) + 0.8
		var left: float = float(atk["hit_time"]) - e._state_t
		if d2 < rng and left <= 0.14 and left > -0.04:
			want_dash = true
	if want_dash and hero.dash_cooldown <= 0.0 and hero.state != 2:
		var dir := move if move.length() > 0.1 else -aim
		_set_move(dir)
		_tap(&"dash")
	move = _steer(slice, hero.global_position, move)
	# stuck behind a pillar: wander for a moment
	if _unstick > 0.0:
		_unstick -= delta
		move = _unstick_dir
	elif move.length() > 0.1:
		_stuck_t += delta
		if hero.global_position.distance_to(_stuck_pos) > 0.4:
			_stuck_pos = hero.global_position
			_stuck_t = 0.0
		elif _stuck_t > 1.0:
			_unstick = 0.6
			_unstick_dir = Vector2.from_angle(randf() * TAU)
			_stuck_t = 0.0
	_set_move(move)
	_set_aim(aim)


## Turns `move` aside when a step along it would walk into one of the room shape's pits or masonry, as a player would
## walk round the edge (room_shape.gd).
func _steer(slice: Node3D, at: Vector3, move: Vector2) -> Vector2:
	if move.length() < 0.1:
		return move
	for turn: float in [0.0, 0.5, 1.0, 1.4, 1.8]:
		for side: float in [_steer_sign, -_steer_sign]:
			var d := move.rotated(turn * side)
			var ahead := at + Vector3(d.x, 0.0, d.y).normalized() * 1.2
			if slice.is_on_floor(ahead, 0.45):
				if turn > 0.0:
					_steer_sign = side
				return d
	return move


## Decides whether to cast this frame and presses the button; returns true if it did (at most one cast per frame).
## By kind, whichever button it is on: Wave of Blood when two or more enemies or the boss are inside its radius;
## Blood Plague along the line crossing the most enemies not already rotting (two or more, or one Witness or boss out
## of sword reach); Feral Thirst when hurt (below 80%) with an enemy in reach; Blood Price at the nearest enemy in its
## reach while above 60% health; Hemorrhage when the rot left to burst adds up to 25. Casting is a choice, not a
## reflex, so `skill` does not gate it.
func _plan_cast(slice: Node3D, hero: Node3D, hpos: Vector2, living: Array, reach: float) -> bool:
	_cast_aim = Vector2.ZERO
	if not bot.abilities_on() or hero.state == 2 or living.is_empty():
		return false
	var ab: Node = slice.abilities
	for slot: int in [1, 0]:
		if not ab.can_use(slot):
			continue
		var def: Dictionary = ab.slot_def(slot)
		var action := &"ability_1" if slot == 0 else &"ability_2"
		var cast := false
		match str(def["kind"]):
			"burst":
				cast = _want_wave(def, hpos, living)
			"projectile":
				cast = _want_plague(def, hpos, living, reach)
				if cast:
					_held_aim = _cast_aim
					_held_frames = 3
			"buff":  # Feral Thirst: when hurt and something is in sword reach
				cast = hero.health < hero.max_health * 0.8 and _nearest_within(hpos, living, reach + 0.3) != null
			"strike":  # Blood Price: with health to spare, at the nearest enemy in its reach
				var t: Node3D = _nearest_within(hpos, living, float(def["range"]) * 0.85)
				if t != null and hero.health > hero.max_health * 0.6:
					_cast_aim = (Vector2(t.global_position.x, t.global_position.z) - hpos).normalized()
					cast = true
			"detonate":  # Hemorrhage: when the rot left to burst is worth it
				var left := 0.0
				for e: Node3D in living:
					left += float(e.plague_left) * float(e.get("_plague_dps"))
				cast = left >= 25.0
		if cast:
			_tap(action)
			return true
	return false


## Wave of Blood: two or more enemies, or the boss, inside its radius.
func _want_wave(def: Dictionary, hpos: Vector2, living: Array) -> bool:
	var radius := float(def["radius"])
	var inside := 0
	for e: Node3D in living:
		if hpos.distance_to(Vector2(e.global_position.x, e.global_position.z)) - float(e.radius) <= radius * 0.9:
			inside += 1
			if bool(e.data.get("boss", false)):
				return true
	return inside >= 2


## Blood Plague: along the line that crosses the most enemies not already rotting (sets _cast_aim).
func _want_plague(def: Dictionary, hpos: Vector2, living: Array, reach: float) -> bool:
	var flight := float(def["range"]) + 0.6
	var size := float(def["size"])
	var best_score := 0
	for t: Node3D in living:
		var tpos := Vector2(t.global_position.x, t.global_position.z)
		var dir := (tpos - hpos).normalized()
		var score := 0
		for e: Node3D in living:
			var rel := Vector2(e.global_position.x, e.global_position.z) - hpos
			var along := rel.dot(dir)
			if along < 0.0 or along > flight + float(e.radius) or float(e.plague_left) > 1.0:
				continue
			if absf(rel.dot(Vector2(-dir.y, dir.x))) <= size + float(e.radius):
				score += 1
		var lone_prize: bool = t.data.has("gaze") or bool(t.data.get("boss", false))
		if lone_prize and hpos.distance_to(tpos) > reach and float(t.plague_left) <= 1.0:
			score += 1  # a Witness or the boss is worth a clot on its own
		if score > best_score:
			best_score = score
			_cast_aim = dir
	return best_score >= 2


func _nearest_within(hpos: Vector2, living: Array, dist: float) -> Node3D:
	var best: Node3D = null
	for e: Node3D in living:
		var d := hpos.distance_to(Vector2(e.global_position.x, e.global_position.z)) - float(e.radius)
		if d <= dist:
			dist = d
			best = e
	return best


## Sideways step out of any locked stare lane the hero is standing in; ZERO when there is none or it was not noticed.
func _lane_dodge(slice: Node3D, hpos: Vector2) -> Vector2:
	var stares: Dictionary = slice.director.get("_stares")
	for e in stares.keys():
		var st: Dictionary = stares[e]
		var key := "lane%d" % (e.get_instance_id() if is_instance_valid(e) else 0)
		if not is_instance_valid(e) or not bool(st.get("lane_locked", false)) or not st.has("aim"):
			_rolled.erase(key)
			continue
		var gaze: Dictionary = e.data["gaze"]
		var aim := Vector2((st["aim"] as Vector3).x, (st["aim"] as Vector3).z)
		var rel := hpos - Vector2(e.global_position.x, e.global_position.z)
		var half := float(gaze.get("width_max", 1.6)) * 0.5 + 0.4
		var side := rel.dot(Vector2(-aim.y, aim.x))
		if rel.dot(aim) <= 0.0 or absf(side) > half + 0.8:
			continue
		if not _rolled.has(key):
			_rolled[key] = randf() < bot.skill()
		if _rolled[key]:
			return Vector2(-aim.y, aim.x) * (1.0 if side >= 0.0 else -1.0)
	return Vector2.ZERO


func _set_move(v: Vector2) -> void:
	_axis(&"move_right", &"move_left", v.x)
	_axis(&"move_down", &"move_up", v.y)


func _set_aim(v: Vector2) -> void:
	if v.length() < 0.1:
		return
	_axis(&"aim_right", &"aim_left", v.x)
	_axis(&"aim_down", &"aim_up", v.y)


func _axis(pos: StringName, neg: StringName, value: float) -> void:
	if value > 0.01:
		Input.action_press(pos, minf(value, 1.0))
		Input.action_release(neg)
	elif value < -0.01:
		Input.action_press(neg, minf(-value, 1.0))
		Input.action_release(pos)
	else:
		Input.action_release(pos)
		Input.action_release(neg)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	_pressed[action] = 2


func _release_held() -> void:
	for a in _pressed.keys():
		_pressed[a] -= 1
		if _pressed[a] <= 0:
			Input.action_release(a)
			_pressed.erase(a)
