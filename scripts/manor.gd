extends "res://scripts/style_test.gd"
## The Manor hub. Above ground it is one open floor plan (data/manor_layout.json, built by manor_map.gd): the great
## hall in the middle, with the Library, Chapel and Training Yard opening off it, the Servants' quarters sealed behind
## fallen beams, stairs down to the Crypt, and the cellar stairs that start a run. The camera follows the hero. Below
## ground rooms (the Crypt) are their own area: a fresh load of this scene with `area` set to the room id. At a room's
## furnishing press interact (E / pad Y) to restore it with coin brought home from runs. Builds on style_test.gd for the
## look and acts as the "world" for the player actor (movement only, no combat).
## Design: docs/MANOR.md, data: data/manor.json (rooms, tiers) and data/manor_layout.json (the plan).

const MetaSave := preload("res://scripts/meta.gd")
const PlayerActor := preload("res://scripts/player.gd")
const Station := preload("res://scripts/manor_station.gd")
const ManorMenu := preload("res://scripts/manor_menu.gd")
const LoadoutMenu := preload("res://scripts/loadout_menu.gd")
const Basin := preload("res://scripts/blood_basin.gd")
const ManorMap := preload("res://scripts/manor_map.gd")
const Sfx := preload("res://scripts/sfx.gd")

const HALL := "hall"
const CELLAR := "cellar"
const LAYOUT := "res://data/manor_layout.json"
const DECALS := "res://assets/decals/manor/%s.png"
const STAIRS_NOTICE := 3.0  # standing this close to stairs shows where they lead
const INTERACT_REACH := 1.5  # distance from the furnishing's edge at which interact works
const ROOM_STATION_AT := Vector3(0.0, 0.0, -2.4)  # an underground room's furnishing
const EXIT_Z := 5.0  # an underground room's way back up is a glowing threshold at its south end
const EXIT_RANGE := 1.4
const ROOM_STATION_SIZE := 1.4
const CAM_LEAD := Vector2(9.0, 6.0)  # how far the camera's view reaches from its target (x, and z either way)
const CAM_FOLLOW := 4.0
const AMBIENT := {  # per-room tint of the dark
	"shelf": Color(0.3, 0.22, 0.17), "altar": Color(0.2, 0.18, 0.36), "tomb": Color(0.18, 0.26, 0.26),
	"yard": Color(0.3, 0.27, 0.22), "pantry": Color(0.26, 0.22, 0.2)}
const CANDLE_DIM := 0.6  # the Manor is mostly dark: only a few candles still burn

var hero: Node3D
var mods := {"hurt_taken": 1.0}  # the player actor reads this from its world
var meta := MetaSave.new()
var stations: Array[Node3D] = []
var area := HALL  # which part of the Manor this scene is showing: the open hall or an underground room id
var map: Node3D  # manor_map.gd, above ground only

var _layout: Dictionary
var _menu: CanvasLayer
var _loadout_menu: CanvasLayer
var _near: Node3D
var _leaving := false
var _in_area := ""  # the plan area the hero stood in last frame, to name it on entering
var _coin_label: Label
var _runs_label: Label
var _prompt: Label
var _message: Label
var _fade: ColorRect


func _ready() -> void:
	_layout = SpriteFactory.load_json(LAYOUT)
	area = str(Engine.get_meta(&"manor_area", HALL))
	light_rng.seed = 7  # the same candles and sconces in the same places every visit
	if area != HALL and not (_layout["underground"] as Array).has(area):
		area = HALL  # rooms above ground are part of the open plan now
	super()
	if area == HALL:
		_build_stations()
	else:
		_build_room()
	hero = PlayerActor.new()
	add_child(hero)
	hero.setup(self, cam, SpriteFactory.load_json("res://data/player.json"))
	hero.global_position = _spawn_point()
	_snap_camera()
	_menu = ManorMenu.new()
	add_child(_menu)
	_menu.restored.connect(_on_restored)
	_loadout_menu = LoadoutMenu.new()
	add_child(_loadout_menu)
	_build_hud()
	_in_area = _area_id_at(hero.global_position)
	if map != null:
		map.snap_fade(_in_area)
	if area == HALL and meta.runs == 0 and meta.coin == 0:
		_show_message(str(meta.data.get("intro", "")), 5.0)


## The base class builds demo characters; the hub spawns the real hero in _ready instead.
func _build_characters() -> void:
	pass


func _build_pillars() -> void:
	pass


func _build_floor_and_walls() -> void:
	if area != HALL:
		super()
		return
	map = ManorMap.new()
	add_child(map)
	map.setup(_layout)
	var wall_img := _load_image("res://assets/tiles/wall_brick.png")
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = ImageTexture.create_from_image(wall_img)
	wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	wall_mat.uv1_triplanar = true
	wall_mat.uv1_world_triplanar = true
	wall_mat.uv1_scale = Vector3.ONE * (PIXELS_PER_METER / float(wall_img.get_width()))
	wall_mat.roughness = 0.9
	map.build(_load_image("res://assets/tiles/floor_stone.png"), wall_mat, atmo.wet_floor)


func _build_props() -> void:
	if area != HALL:
		super()
	else:
		var flames: Array[Vector3] = []
		for a: Dictionary in _layout["areas"]:
			var r: Array = a["rect"]
			var w := float(r[2]) - float(r[0])
			var spots: Array = a.get("candles", [[0.2, 0.0], [0.8, 0.0]])  # [fraction across, metres in from the north]
			for c: Array in spots:  # one at the north edge hangs on the wall as a sconce if there is wall to hang it on
				var x := float(r[0]) + w * float(c[0])
				var north := float(r[1])
				var sconce := LightProps.pick("sconce", light_rng) if float(c[1]) == 0.0 and _sconce_fits(x, north) else ""
				if sconce != "":
					var at := Vector3(x, LightProps.sconce_mount(), north)
					flames.append(add_light(self, LightProps.make(sconce), at, SCONCE_FORWARD, false))
				else:
					var candle := LightProps.make(LightProps.pick("candle", light_rng))
					flames.append(add_light(self, candle, Vector3(x, 0.0, north + 0.6 + float(c[1])), CANDLE_FORWARD))
			for d: Array in a.get("decals", []):  # [art, x, z] lying on the floor
				var decal := SpriteFactory.flat(load(DECALS % str(d[0])) as Texture2D)
				decal.position += Vector3(float(d[1]), 0.0, float(d[2]))
				add_child(decal)
		atmo.add_embers(self, flames)
		var b: Rect2 = map.bounds()
		atmo.add_mist(self, b.size + b.get_center().abs() * 2.0)
		atmo.add_dust(self, b.size)
	for i in candle_base_energy.size():
		candle_base_energy[i] *= CANDLE_DIM


## A sconce needs solid wall behind it, a metre either side, and no window there. Only an outer wall (nothing open
## beyond it): a wall between two rooms fades while you are in the room it hides, and the sconce would float.
func _sconce_fits(x: float, north: float) -> bool:
	for dx: float in [-0.8, 0.0, 0.8]:
		if map.is_open_at(x + dx, north - 0.5) or map.is_open_at(x + dx, north - 1.5):
			return false
	for win: Array in _layout.get("windows", []):
		if absf(float(win[0]) - x) < 1.6 and absf(float(win[1]) - north) < 0.5:
			return false
	return true


# ------------------------------------------------------------ world for the hero ---
func resolve(pos: Vector3, radius: float) -> Vector3:
	var p := Vector3(pos.x, 0.0, pos.z)
	if map != null:
		# Slide along walls: keep each axis of the move only if it stays clear (always let a hero stuck in a wall out).
		var from: Vector3 = hero.global_position if hero != null else p
		if map.circle_clear(from, radius):
			p = Vector3(pos.x, 0.0, from.z)
			if not map.circle_clear(p, radius):
				p.x = from.x
			p.z = pos.z
			if not map.circle_clear(p, radius):
				p.z = from.z
	else:
		p.x = clampf(p.x, -room_size.x / 2.0 + 0.8, room_size.x / 2.0 - 0.8)
		p.z = clampf(p.z, -room_size.y / 2.0 + 0.6, room_size.y / 2.0 - 0.6)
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


## Where the hero stands on arriving: at the top of the stairs they came up, or in the hall on a first visit.
func _spawn_point() -> Vector3:
	if area != HALL:
		return Vector3(0.0, 0.0, EXIT_Z - 1.8)
	var spawn: Dictionary = _layout["spawn"]
	var at: Array = spawn.get(str(Engine.get_meta(&"manor_from", "")), spawn["start"])
	return Vector3(float(at[0]), 0.0, float(at[1]))


# --------------------------------------------------------------------- building ---
## Each restorable area's furnishing at its spot in the plan, plus the Training Yard's Blood Basin.
func _build_stations() -> void:
	for a: Dictionary in _layout["areas"]:
		if not a.has("room"):
			continue
		var def := meta.room_def(str(a["room"]))
		var at: Array = a["station"]
		var station: Node3D = Station.new()
		add_child(station)
		station.setup(def, meta.tier_of(str(def["id"])), 1.0)
		station.position = Vector3(float(at[0]), 0.0, float(at[1]))
		stations.append(station)
		var r: Array = a["rect"]
		var glow := OmniLight3D.new()  # each room's own tint of the dark
		glow.light_color = AMBIENT.get(str(def["kind"]), Color(0.3, 0.3, 0.35)) * 2.0
		glow.light_energy = 0.6
		glow.omni_range = maxf(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])) * 0.7
		glow.position = Vector3((float(r[0]) + float(r[2])) / 2.0, 3.0, (float(r[1]) + float(r[3])) / 2.0)
		add_child(glow)
		if a.has("basin"):
			var basin: Node3D = Basin.new()
			add_child(basin)
			basin.position = Vector3(float(a["basin"][0]), 0.0, float(a["basin"][1]))
			stations.append(basin)


## An underground room (the Crypt): its furnishing and the way back up.
func _build_room() -> void:
	var def := meta.room_def(area)
	var station: Node3D = Station.new()
	add_child(station)
	station.setup(def, meta.tier_of(area), ROOM_STATION_SIZE)
	station.position = ROOM_STATION_AT
	stations.append(station)
	_build_exit_pad()
	env.ambient_light_color = AMBIENT.get(str(def["kind"]), env.ambient_light_color)
	env.ambient_light_energy = 1.1  # a room is smaller and warmer than the hall


func _build_exit_pad() -> void:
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
	label.text = "UP TO THE GREAT HALL"
	label.font_size = 32
	label.pixel_size = 0.01
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.position = Vector3(0.0, 0.4, EXIT_Z + 0.7)
	add_child(label)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_coin_label = _hud_label(layer, Vector2(14.0, 10.0), 26, Color(1.0, 0.85, 0.35))
	_runs_label = _hud_label(layer, Vector2(14.0, 44.0), 15, Color(0.8, 0.8, 0.85))
	if area == HALL:
		help_label.text = (
			"WASD / stick move      E / pad Y at a room's furnishing: restore      Blood Basin (Training Yard): abilities"
			+ "      the cellar stairs start a run")
	else:
		help_label.text = "WASD / stick move      E / pad Y restore      the glowing circle leads back up"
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
func _tick(delta: float) -> void:
	_follow_camera(delta)
	if map != null:
		map.update_fade(_in_area, delta)  # in an opening or on stairs this is still the room you came from
	if _leaving or _menu.is_open() or _loadout_menu.is_open():
		return
	_name_area()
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
	if map == null:
		if Vector2(hero.position.x, hero.position.z - EXIT_Z).length() < EXIT_RANGE:
			_go(HALL)
		return
	var stairs: Dictionary = map.stairs_at(hero.global_position)
	if not stairs.is_empty():
		_go(str(stairs["id"]))
		return
	for id in [CELLAR] + (_layout["underground"] as Array):
		var trigger: Array = map.stairs(str(id)).get("trigger", [])
		if trigger.is_empty():
			continue
		var c := Vector2((float(trigger[0]) + float(trigger[2])) / 2.0, (float(trigger[1]) + float(trigger[3])) / 2.0)
		if Vector2(hero.position.x, hero.position.z).distance_to(c) < STAIRS_NOTICE + 1.5:
			_prompt.text = _cellar_hint() if id == CELLAR else _door_hint(str(id))


## The camera follows the hero, but stops at the plan's edges so it never shows much beyond the walls.
func _follow_camera(delta: float) -> void:
	if map == null:
		return
	var want := _camera_target()
	var tilt := deg_to_rad(CAM_TILT_DEG)
	var goal := want + Vector3(0.0, sin(tilt), cos(tilt)) * CAM_DISTANCE
	cam.position = cam.position.lerp(goal, clampf(CAM_FOLLOW * delta, 0.0, 1.0))


func _snap_camera() -> void:
	if map == null:
		return
	var tilt := deg_to_rad(CAM_TILT_DEG)
	cam.position = _camera_target() + Vector3(0.0, sin(tilt), cos(tilt)) * CAM_DISTANCE


func _camera_target() -> Vector3:
	var b: Rect2 = map.bounds()
	var x := hero.global_position.x
	var z := hero.global_position.z
	x = clampf(x, b.position.x + CAM_LEAD.x, b.end.x - CAM_LEAD.x) if b.size.x > CAM_LEAD.x * 2.0 else b.get_center().x
	z = clampf(z, b.position.y + CAM_LEAD.y, b.end.y - CAM_LEAD.y) if b.size.y > CAM_LEAD.y * 2.0 else b.get_center().y
	return Vector3(x, 0.5, z + 0.5)


## Names a room as you walk into it (the plan has no doors to announce it).
func _name_area() -> void:
	var id := _area_id_at(hero.global_position)
	if id == "" or id == _in_area:
		return
	_in_area = id
	for a: Dictionary in _layout["areas"]:
		if str(a["id"]) == id:
			var room := str(a.get("room", ""))
			var status := ""
			if room != "":
				var tier := meta.tier_of(room)
				var top := meta.max_tier(room)
				status = "\nruined" if tier == 0 else ("\nrestored" if tier == top else "\ntier %d of %d" % [tier, top])
			_show_message(str(a["name"]) + status, 1.6)


func _area_id_at(p: Vector3) -> String:
	if map == null:
		return area
	return str(map.area_at(p).get("id", ""))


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


## Take the stairs (or the way back up): fade out, then either start a run (the cellar) or reload this scene showing
## another area. Coming back, you arrive at the top of the stairs you took.
func _go(target: String) -> void:
	_leaving = true
	if target == HALL:
		Engine.set_meta(&"manor_area", HALL)
		Engine.set_meta(&"manor_from", area)
	elif target == CELLAR:
		Engine.set_meta(&"manor_area", HALL)
		Engine.set_meta(&"manor_from", CELLAR)
	else:
		Engine.set_meta(&"manor_area", target)
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.4)
	await tween.finished
	if target == CELLAR:
		get_tree().change_scene_to_file("res://scenes/slice.tscn")
	else:
		get_tree().reload_current_scene()
