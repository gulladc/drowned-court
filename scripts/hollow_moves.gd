extends RefCounted
## Special attack types for the Hollow Self (and anything else that wants them), driven from enemy.gd:
##   "dash"   Blink strike. A wide line shows where it will dash (tracking you, then locking). At hit_time it dashes
##            `distance` m in `dash_time` s along the line, damaging anything on it, leaving a tracer behind.
##   "wave"   Crescent wave(s): fires `count` slashes spread over `spread_degrees`, each a slow dodgeable projectile.
##   "echoes" Summons `count` translucent copies around the hero; each shows its own line and dashes down it.
## Data keys for each live next to the attack in data/enemies/*.json. See docs/SANITY.md (final stand).

const GazeBeam := preload("res://scripts/gaze_beam.gd")
const Afterimage := preload("res://scripts/afterimage.gd")
const HollowWave := preload("res://scripts/hollow_wave.gd")
const HollowEcho := preload("res://scripts/hollow_echo.gd")
const PlayerActor := preload("res://scripts/player.gd")
const Sfx := preload("res://scripts/sfx.gd")

const TYPES := ["dash", "wave", "echoes"]

var _e: Node3D  # the enemy
var _world: Node3D
var _beam: Node3D
var _aim := Vector2.RIGHT
var _locked := false
var _dash_left := 0.0
var _dash_hit := false
var _trail_acc := 0.0


func _init(enemy: Node3D) -> void:
	_e = enemy
	_world = enemy.world


static func handles(atk: Dictionary) -> bool:
	return str(atk.get("type", "melee")) in TYPES


## True when the segment a-b passes within `reach` of point p (flat distance, floor plane).
static func segment_hits(a: Vector3, b: Vector3, p: Vector3, reach: float) -> bool:
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	var ap := Vector2(p.x, p.z) - a2
	var len2 := ab.length_squared()
	var t := clampf(ap.dot(ab) / len2, 0.0, 1.0) if len2 > 0.000001 else 0.0
	return ap.distance_to(ab * t) <= reach


func begin(atk: Dictionary, dir: Vector2) -> void:
	_aim = dir
	_locked = false
	_dash_left = 0.0
	_dash_hit = false
	var kind := str(atk["type"])
	if kind == "echoes":
		_summon_echoes(atk)
		return
	if _beam == null:
		_beam = GazeBeam.new()
		_beam.soft = true
		_world.add_child(_beam)
		_beam.setup(_color(atk), true)
	var wide := float(atk.get("width", 0.5))
	_beam.width_min = wide * 0.6
	_beam.width_max = wide
	_beam.visible = true


## Called every frame of an attack of one of these types (wind-up and the dash itself).
func tick(atk: Dictionary, t: float, delta: float) -> void:
	var kind := str(atk["type"])
	if kind == "echoes":
		return
	var hit_time := float(atk["hit_time"])
	if t < hit_time and _beam != null:
		var frac := clampf(t / hit_time, 0.0, 1.0)
		_locked = frac >= float(atk.get("lock", 0.7))
		if not _locked:
			var off: Vector3 = _e.target.global_position - _e.global_position
			var want := Vector2(off.x, off.z)
			if want.length() > 0.1:
				_aim = want.normalized()
				_e.set_aim(_aim)
		var length := float(atk.get("distance", 8.0)) if kind == "dash" else float(atk.get("length", 12.0))
		var from: Vector3 = _e.global_position
		var to := from + Vector3(_aim.x, 0.0, _aim.y) * length
		_beam.update_line(from, to, frac, _locked, _e.target.global_position)
	if _dash_left > 0.0 and delta > 0.0:
		_dash_step(atk, delta)


## The attack's moment: start the dash or throw the waves.
func fire(atk: Dictionary) -> void:
	if _beam != null:
		_beam.visible = false
	match str(atk["type"]):
		"dash":
			_dash_left = float(atk["distance"])
			_dash_hit = false
			_trail_acc = 0.0
			Sfx.play(_e, &"swing", -2.0)
		"wave":
			_throw_waves(atk)
		"echoes":
			pass  # the echoes run their own timers


func cancel() -> void:
	if _beam != null:
		_beam.visible = false
	_dash_left = 0.0


func _dash_step(atk: Dictionary, delta: float) -> void:
	var speed := float(atk["distance"]) / maxf(float(atk.get("dash_time", 0.16)), 0.05)
	var step := minf(speed * delta, _dash_left)
	var before: Vector3 = _e.global_position
	_e.slide(_aim * (step / delta), delta)
	var after: Vector3 = _e.global_position
	var moved := Vector2(after.x - before.x, after.z - before.z).length()
	_dash_left -= step
	if moved < step * 0.5:
		_dash_left = 0.0  # a pillar or wall stopped it
	_trail(after - before, moved)
	var reach := float(atk.get("width", 1.2)) * 0.5 + float(_e.target.radius)
	var dodging: bool = _e.target.state == PlayerActor.State.DASH
	if not _dash_hit and not dodging and segment_hits(before, after, _e.target.global_position, reach):
		_dash_hit = true
		_e.hurt_target(atk)  # the dash can be dodged by dashing through it (hero invulnerability)


func _trail(path: Vector3, moved: float) -> void:
	if not _e.data.has("afterimage"):
		return
	var cfg: Dictionary = _e.data["afterimage"]
	_trail_acc += moved
	var gap := float(cfg.get("dash_gap", 0.4))
	while _trail_acc >= gap:
		_trail_acc -= gap
		var back: Vector3 = -path.normalized() * _trail_acc
		Afterimage.spawn(
			_e.sprite, _world, back, _tint(cfg), float(cfg.get("life", 0.4)), float(cfg.get("alpha", 0.5)))


func _tint(cfg: Dictionary) -> Color:
	var c: Array = cfg.get("color", [0.6, 0.35, 1.0])
	return Color(float(c[0]), float(c[1]), float(c[2]))


func _color(atk: Dictionary) -> Color:
	var c: Array = (atk.get("telegraph", {}) as Dictionary).get("color", [0.62, 0.38, 0.98])
	return Color(float(c[0]), float(c[1]), float(c[2]))


func _throw_waves(atk: Dictionary) -> void:
	var count := int(atk.get("count", 1))
	if int(atk.get("phase_count_bonus", 0)) > 0 and _e.phases_reached() >= 1:
		count += int(atk["phase_count_bonus"])
	var spread := deg_to_rad(float(atk.get("spread_degrees", 0.0)))
	Sfx.play(_e, &"swing", -4.0)
	for i in count:
		var off := 0.0 if count == 1 else lerpf(-spread / 2.0, spread / 2.0, float(i) / float(count - 1))
		var dir := _aim.rotated(off)
		var wave := HollowWave.new()
		wave.configure(_world, _e.target, Vector3(dir.x, 0.0, dir.y), atk, _color(atk))
		_world.add_child(wave)
		wave.global_position = _e.global_position + Vector3(dir.x, 0.0, dir.y) * 1.2


func _summon_echoes(atk: Dictionary) -> void:
	var count := int(atk.get("count", 3))
	var base := randf() * TAU
	var delay := float(atk.get("echo_delay", 1.0))
	var hero_pos: Vector3 = _e.target.global_position
	for i in count:
		var angle := base + TAU * float(i) / float(count)
		var pos := hero_pos + Vector3(cos(angle), 0.0, sin(angle)) * float(atk.get("echo_distance", 6.5))
		for attempt in 6:  # pull inwards until it stands on the floor
			if _world.is_on_floor(pos, 0.8):
				break
			pos = hero_pos + (pos - hero_pos) * 0.8
		var echo := HollowEcho.new()
		echo.configure(
			_world, _e.target, atk, delay + float(atk.get("echo_stagger", 0.25)) * i, _color(atk),
			str(_e.data["sheet"]))
		_world.add_child(echo)
		echo.global_position = pos
