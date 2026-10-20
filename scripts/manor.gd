extends "res://scripts/style_test.gd"
## The Manor hub: the family's ruined great hall with a door to each restorable room, plus the cellar door that starts a
## run. Walk through a door to enter that room (a fresh load of this same scene, see `area`); inside, stand by the
## furnishing and press interact (E / pad Y) to restore it with coin brought home from runs. Builds on style_test.gd for
## the look and acts as the "world" for the player actor (movement only, no combat).
## Design: docs/MANOR.md, data: data/manor.json.

const MetaSave := preload("res://scripts/meta.gd")
const PlayerActor := preload("res://scripts/player.gd")
const Station := preload("res://scripts/manor_station.gd")
const ManorMenu := preload("res://scripts/manor_menu.gd")
const LoadoutMenu := preload("res://scripts/loadout_menu.gd")
const Basin := preload("res://scripts/blood_basin.gd")
const Sfx := preload("res://scripts/sfx.gd")

const HALL := "hall"
const CELLAR := "cellar"
const CELLAR_X := 7.0  # the cellar door is the last on the north wall, after the rooms' doors (door_x in manor.json)
const BASIN_AT := Vector3(-4.6, 0.0, 1.0)  # the Training Yard's Blood Basin, left of the dummy
const DOOR_Z := -5.55
const DOOR_RANGE := 1.4
const DOOR_NOTICE := 3.0  # the hall shows what a room needs when you stand this close to its door
const INTERACT_REACH := 1.5  # distance from the furnishing's edge at which interact works
const ROOM_STATION_AT := Vector3(0.0, 0.0, -2.4)
const EXIT_Z := 5.0  # a room's way back is a glowing threshold at the south end: a door frame there would hide the hero
const ROOM_STATION_SIZE := 1.4
const AMBIENT := {  # per-room tint of the dark
	"shelf": Color(0.3, 0.22, 0.17), "altar": Color(0.2, 0.18, 0.36), "tomb": Color(0.18, 0.26, 0.26),
	"yard": Color(0.3, 0.27, 0.22)}
const CANDLE_DIM := 0.45  # the hall is mostly dark: only a few candles still burn

var hero: Node3D
var mods := {"hurt_taken": 1.0}  # the player actor reads this from its world
var meta := MetaSave.new()
var stations: Array[Node3D] = []
var area := HALL  # which part of the Manor this scene is showing: the hall or a room id

var _doors: Array[Dictionary] = []  # {x, z, target}
var _menu: CanvasLayer
var _loadout_menu: CanvasLayer
var _near: Node3D
var _leaving := false
var _coin_label: Label
var _runs_label: Label
var _prompt: Label
var _message: Label
var _fade: ColorRect


func _ready() -> void:
	area = str(Engine.get_meta(&"manor_area", HALL))
	if area != HALL and meta.room_def(area).is_empty():
		area = HALL
	super()
	if area == HALL:
		_build_hall_doors()
	else:
		_build_room()
	hero = PlayerActor.new()
	add_child(hero)
	hero.setup(self, cam, SpriteFactory.load_json("res://data/player.json"))
	hero.global_position = _spawn_point()
	_menu = ManorMenu.new()
	add_child(_menu)
	_menu.restored.connect(_on_restored)
	_loadout_menu = LoadoutMenu.new()
	add_child(_loadout_menu)
	_build_hud()
	if area == HALL and meta.runs == 0 and meta.coin == 0:
		_show_message(str(meta.data.get("intro", "")), 5.0)


## The base class builds demo characters; the hub spawns the real hero in _ready instead.
func _build_characters() -> void:
	pass


func _build_pillars() -> void:
	pass


func _build_props() -> void:
	super()
	for i in candle_base_energy.size():
		candle_base_energy[i] *= CANDLE_DIM


# ------------------------------------------------------------ world for the hero ---
func resolve(pos: Vector3, radius: float) -> Vector3:
	var p := Vector3(
		clampf(pos.x, -ROOM_W / 2.0 + 0.8, ROOM_W / 2.0 - 0.8),
		0.0,
		clampf(pos.z, -ROOM_H / 2.0 + 0.6, ROOM_H / 2.0 - 0.6))
	for s in stations:
		var d := Vector2(p.x - s.position.x, p.z - s.position.z)
		var min_d: float = radius + (s as Node3D).get("radius")
		if d.length() < min_d:
			var n := d.normalized() if d.length() > 0.001 else Vector2.DOWN
			p.x = s.position.x + n.x * min_d
			p.z = s.position.z + n.y * min_d
	return p


## There is nothing to hit in the Manor.
func player_swing(_attacker: Node3D, _dir: Vector2, _atk: Dictionary) -> void:
	pass


## Abilities do nothing at home (ability_2 shares E / pad Y with interact).
func use_ability(_slot: int, _aim: Vector2) -> bool:
	return false


func aim_ability(_slot: int, _aim: Vector2) -> bool:
	return false


## Where the hero stands on arriving: just inside the door they came through.
func _spawn_point() -> Vector3:
	if area != HALL:
		return Vector3(0.0, 0.0, EXIT_Z - 1.8)
	var from := str(Engine.get_meta(&"manor_from", ""))
	for d in _doors:
		if d["target"] == from:
			return Vector3(float(d["x"]), 0.0, DOOR_Z + 2.2)
	return Vector3(0.0, 0.0, 2.0)


# --------------------------------------------------------------------- building ---
func _build_hall_doors() -> void:
	for room: Dictionary in meta.rooms():
		var id := str(room["id"])
		_doors.append(_build_door(float(room["door_x"]), id, _status_text(id), _door_color(id)))
	_doors.append(_build_door(CELLAR_X, CELLAR, "THE CELLAR\ndescend", Color(0.55, 0.3, 0.95)))


func _build_room() -> void:
	var def := meta.room_def(area)
	var station: Node3D = Station.new()
	add_child(station)
	station.setup(def, meta.tier_of(area), ROOM_STATION_SIZE)
	station.position = ROOM_STATION_AT
	stations.append(station)
	if str(def["kind"]) == "yard":
		var basin: Node3D = Basin.new()
		add_child(basin)
		basin.position = BASIN_AT
		stations.append(basin)
	_doors.append(_build_exit_pad())
	env.ambient_light_color = AMBIENT.get(str(def["kind"]), env.ambient_light_color)
	env.ambient_light_energy = 1.1  # a room is smaller and warmer than the hall


func _build_exit_pad() -> Dictionary:
	var color := Color(0.75, 0.7, 0.55)
	var pad := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.04
	pad.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	pad.material_override = mat
	pad.position = Vector3(0.0, 0.03, EXIT_Z)
	add_child(pad)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.2, EXIT_Z - 0.4)
	light.light_color = color
	light.omni_range = 4.0
	light.light_energy = 0.9
	add_child(light)
	var label := Label3D.new()
	label.text = "THE GREAT HALL"
	label.font_size = 32
	label.pixel_size = 0.01
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.position = Vector3(0.0, 0.4, EXIT_Z + 0.7)
	add_child(label)
	return {"x": 0.0, "z": EXIT_Z, "target": HALL}


func _status_text(id: String) -> String:
	var def := meta.room_def(id)
	var tier := meta.tier_of(id)
	var top := (def["tiers"] as Array).size()
	var status := "ruined" if tier == 0 else ("restored" if tier == top else "tier %d of %d" % [tier, top])
	return "%s\n%s" % [str(def["name"]).to_upper(), status]


func _door_color(id: String) -> Color:
	var t := float(meta.tier_of(id)) / float((meta.room_def(id)["tiers"] as Array).size())
	return Color(0.4, 0.42, 0.55).lerp(Color(1.0, 0.75, 0.4), t)


func _build_door(x: float, target: String, text: String, color: Color) -> Dictionary:
	var door := Node3D.new()
	door.position = Vector3(x, 0.0, DOOR_Z)
	add_child(door)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.2, 0.19, 0.25)
	stone.roughness = 0.9
	for part: Array in [
		[Vector3(0.45, 3.2, 0.5), Vector3(-1.1, 1.6, 0.0)],
		[Vector3(0.45, 3.2, 0.5), Vector3(1.1, 1.6, 0.0)],
		[Vector3(2.65, 0.5, 0.5), Vector3(0.0, 3.2, 0.0)],
	]:
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		box.mesh = mesh
		box.material_override = stone
		box.position = part[1]
		door.add_child(box)
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 2.9)
	glow.mesh = quad
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.albedo_color = Color(color.r, color.g, color.b, 0.5)
	glow.material_override = glow_mat
	glow.position = Vector3(0.0, 1.45, -0.05)
	door.add_child(glow)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.5, 0.8)
	light.light_color = color
	light.omni_range = 4.5
	light.light_energy = 1.4
	door.add_child(light)
	var label := Label3D.new()
	label.text = text
	label.font_size = 40
	label.pixel_size = 0.01
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color.lerp(Color.WHITE, 0.35)
	label.position = Vector3(0.0, 0.3, 1.9)  # on the floor in front: the top of the door is off-screen
	door.add_child(label)
	return {"x": x, "z": DOOR_Z, "target": target}


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_coin_label = _hud_label(layer, Vector2(14.0, 10.0), 26, Color(1.0, 0.85, 0.35))
	_runs_label = _hud_label(layer, Vector2(14.0, 44.0), 15, Color(0.8, 0.8, 0.85))
	if area == HALL:
		help_label.text = "WASD / stick move      walk through a door to enter      the cellar door starts a run"
	elif meta.room_def(area).get("kind") == "yard":
		help_label.text = (
			"WASD / stick move      E / pad Y: restore at the dummy, choose abilities at the basin"
			+ "      the glowing circle leads to the hall")
	else:
		help_label.text = "WASD / stick move      E / pad Y restore      the glowing circle at the bottom leads to the hall"
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.offset_left = 14.0
	help_label.offset_top = -34.0
	_prompt = _hud_label(layer, Vector2.ZERO, 24, Color(0.95, 0.9, 0.7))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -100.0
	_prompt.offset_bottom = -60.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message = _hud_label(layer, Vector2.ZERO, 30, Color(0.9, 0.85, 0.95))
	_message.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_message.offset_left = 160.0
	_message.offset_right = -160.0
	_message.offset_top = 380.0
	_message.offset_bottom = 470.0
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.modulate.a = 0.0
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0.0, 0.0, 0.0, 1.0)
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.6)
	_refresh_hud()


func _hud_label(layer: CanvasLayer, at: Vector2, size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(label)
	return label


func _refresh_hud() -> void:
	_coin_label.text = "Coin  %d" % meta.coin
	_runs_label.text = "Descents %d     Victories %d     Deepest room %d" % [meta.runs, meta.wins, meta.best_room]


func _show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(_message, "modulate:a", 0.0, 0.8)


# ---------------------------------------------------------------------- runtime ---
func _tick(_delta: float) -> void:
	if _leaving or _menu.is_open() or _loadout_menu.is_open():
		return
	_near = null
	var best := INTERACT_REACH
	for st in stations:
		var d := Vector2(hero.position.x - st.position.x, hero.position.z - st.position.z).length()
		d -= float(st.get("radius"))
		if d < best:
			best = d
			_near = st
	_prompt.text = ""
	if _near != null and _near.get("room_id") == Basin.ROOM_ID:
		_prompt.text = "[E]  The Blood Basin    choose your abilities"
		if Input.is_action_just_pressed("interact"):
			_loadout_menu.open(meta)
	elif _near != null:
		var id: String = _near.get("room_id")
		var nxt := meta.next_tier(id)
		var line := "restored" if nxt.is_empty() else "%d coin to restore" % int(nxt["cost"])
		_prompt.text = "[E]  %s    %s" % [str(_near.get("title")), line]
		if Input.is_action_just_pressed("interact"):
			_menu.open(meta.room_def(id), meta)
	var door := _nearest_door()
	if door.is_empty():
		return
	var dist := Vector2(hero.position.x - float(door["x"]), hero.position.z - float(door["z"])).length()
	if dist < DOOR_RANGE:
		_go(str(door["target"]))
	elif area == HALL and dist < DOOR_NOTICE:
		_prompt.text = _cellar_hint() if door["target"] == CELLAR else _door_hint(str(door["target"]))


func _nearest_door() -> Dictionary:
	var best := {}
	var best_d := INF
	for d in _doors:
		var dist := Vector2(hero.position.x - float(d["x"]), hero.position.z - float(d["z"])).length()
		if dist < best_d:
			best_d = dist
			best = d
	return best


func _door_hint(id: String) -> String:
	var nxt := meta.next_tier(id)
	var room_name := str(meta.room_def(id)["name"])
	if nxt.is_empty():
		return "%s    fully restored" % room_name
	return "%s    next: %s, %d coin" % [room_name, str(nxt["name"]), int(nxt["cost"])]


## What you take down: the two equipped abilities (changed at the Training Yard's Blood Basin).
func _cellar_hint() -> String:
	var names: Array[String] = []
	for id in meta.loadout:
		names.append(str(meta.ability_info(id).get("name", id)))
	return "The cellar    abilities: %s (Q), %s (E)" % [names[0], names[1]]


func _on_restored(id: String) -> void:
	for st in stations:
		if st.get("room_id") == id:
			(st as Node3D).call("set_tier", meta.tier_of(id))
			_show_message("%s: %s" % [str(st.get("title")), str(_tier_name(id))], 3.0)
	_refresh_hud()


func _tier_name(id: String) -> String:
	var list: Array = meta.room_def(id)["tiers"]
	return str((list[meta.tier_of(id) - 1] as Dictionary)["name"])


## Walk through a door: fade out, then either start a run (the cellar) or reload this scene showing another area.
func _go(target: String) -> void:
	_leaving = true
	if target == CELLAR:
		Engine.set_meta(&"manor_area", HALL)
		Engine.set_meta(&"manor_from", "")
	elif target == HALL:
		Engine.set_meta(&"manor_area", HALL)
		Engine.set_meta(&"manor_from", area)
	else:
		Engine.set_meta(&"manor_area", target)
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.4)
	await tween.finished
	if target == CELLAR:
		get_tree().change_scene_to_file("res://scenes/slice.tscn")
	else:
		get_tree().reload_current_scene()
