extends Node3D
## Phase 0 style test: a candlelit gothic room rendered HD-2D.
##
## Pixel sprites stand in a real 3D scene (tilted fixed camera, dynamic shadowed
## lights, volumetric fog, depth of field, bloom). The whole scene is built in
## code from the assets in res://assets so it is easy to read, diff and tweak.
##
## Controls: WASD / left stick move, J / left click / X attack.
## Debug:    F1 depth of field, F2 fog, F3 candle lights, F4 vignette,
##           F5 bloom, F12 screenshot (saved under user://screenshots).
## Headless-ish capture: godot --path . -- --shot=/absolute/path/out.png

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const LightProps := preload("res://scripts/light_props.gd")

const TILE_PX := 32
const PIXELS_PER_METER := 32.0  # one 32px tile is one meter
const ROOM_W := 16  # the default room; a run room can set its own size (room_size)
const ROOM_H := 12
const WALL_HEIGHT := 4.0
const CANDLE_FORWARD := 0.55  # a candle's light hangs this far in front of its flame: nearer burns the sprite white
const SCONCE_FORWARD := 0.8

# Camera. Octopath-style: narrow FOV, long distance, fixed tilt, no rotation.
const CAM_TILT_DEG := 50.0
const CAM_DISTANCE := 24.0
const CAM_FOV := 28.0

const MOVE_SPEED := 4.0

# Which sprite sheet the player uses: "player" (procedural placeholder) or "player_pixellab".
const PLAYER_SHEET := "player_pixellab"

# Actors are a Node3D whose origin is the point on the floor under their feet.
# The sprite lives inside it (see _stand_sprite), so position/shadows/lights use the root.
var player: Node3D
var player_sprite: AnimatedSprite3D
var enemy: Node3D
var enemy_sprite: AnimatedSprite3D
var enemy_glow: OmniLight3D
var cam: Camera3D
var cam_attrs: CameraAttributesPractical
var env: Environment
var vignette: ColorRect
var help_label: Label

var candle_lights: Array[OmniLight3D] = []
var candle_base_energy: Array[float] = []
var noise := FastNoiseLite.new()
var atmo := Atmosphere.new()
var room_size := Vector2(ROOM_W, ROOM_H)
var room_root: Node3D  # the room's floor, walls, candles and haze, rebuilt when a room changes size
var room_wall_mat: StandardMaterial3D
var shape_candles: Array[Vector3] = []  # extra candle spots the room's shape asks for (on its pits' lips)
var light_rng := RandomNumberGenerator.new()  # which candle or sconce stands at each spot (the run reseeds it)

var time := 0.0
var attacking := false
var facing := &"e"  # e, w (east art flipped), n, s
var enemy_attack_timer := 2.5
var shot_path := ""
var shot_delay := 1.5


func _ready() -> void:
	noise.seed = 7
	_parse_args()
	_build_environment()
	_build_floor_and_walls()
	_build_props()
	_build_characters()
	_build_camera()
	_build_overlay()


# ------------------------------------------------------------------ setup ---
func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.substr(7)


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.015, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.18, 0.3)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.9
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color(0.55, 0.6, 0.72)
	env.volumetric_fog_emission = Color(0.015, 0.015, 0.03)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_anisotropy = 0.45
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Cold moonlight spilling into the open-roofed room.
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	moon.light_color = Color(0.45, 0.55, 0.95)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 40.0
	add_child(moon)
	atmo.apply_environment(env, moon)


func _load_image(path: String) -> Image:
	var img := (load(path) as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _build_floor_and_walls() -> void:
	# Floor texture: the seamless stone tile repeated, with decals scattered on top for variety.
	if room_root == null:
		room_root = Node3D.new()
		add_child(room_root)
	var floor_tile := _load_image("res://assets/tiles/floor_stone.png")
	var floor_img := Image.create(int(room_size.x) * TILE_PX, int(room_size.y) * TILE_PX, false, Image.FORMAT_RGBA8)
	var step := floor_tile.get_width()
	for y in range(0, floor_img.get_height(), step):
		for x in range(0, floor_img.get_width(), step):
			floor_img.blit_rect(floor_tile, Rect2i(Vector2i.ZERO, floor_tile.get_size()), Vector2i(x, y))
	_scatter_decals(floor_img)
	var rough_img := atmo.wet_floor(floor_img)  # puddles: darker albedo plus a glossy roughness map
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(floor_img)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mat.roughness = 1.0
	floor_mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	floor_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = room_size
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	room_root.add_child(floor_node)

	# Walls: back and both sides, world-space triplanar brick at the same pixel density as the sprites.
	var wall_img := _load_image("res://assets/tiles/wall_brick.png")
	var wall_mat := StandardMaterial3D.new()
	room_wall_mat = wall_mat
	wall_mat.albedo_texture = ImageTexture.create_from_image(wall_img)
	wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	wall_mat.uv1_triplanar = true
	wall_mat.uv1_world_triplanar = true
	wall_mat.uv1_scale = Vector3.ONE * (PIXELS_PER_METER / float(wall_img.get_width()))
	wall_mat.roughness = 0.9
	var half_w := room_size.x / 2.0
	var half_h := room_size.y / 2.0
	_add_wall(Vector3(room_size.x + 1.0, WALL_HEIGHT, 0.5), Vector3(0.0, WALL_HEIGHT / 2.0, -half_h - 0.25), wall_mat)
	_add_wall(Vector3(0.5, WALL_HEIGHT, room_size.y), Vector3(-half_w - 0.25, WALL_HEIGHT / 2.0, 0.0), wall_mat)
	_add_wall(Vector3(0.5, WALL_HEIGHT, room_size.y), Vector3(half_w + 0.25, WALL_HEIGHT / 2.0, 0.0), wall_mat)
	_build_room_shape()


## Overridden by the run: masonry and pits cut out of the room's floor.
func _build_room_shape() -> void:
	pass


## Overridden by the run: false for a candle spot that falls off the room's floor.
func _candle_ok(_p: Vector3) -> bool:
	return true


func _add_wall(size: Vector3, pos: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var node := MeshInstance3D.new()
	node.mesh = box
	node.material_override = mat
	node.position = pos
	room_root.add_child(node)


func _scatter_decals(floor_img: Image) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var blood_center := Vector2(5.5, 6.5) * float(TILE_PX) * room_size / Vector2(ROOM_W, ROOM_H)
	# [decal name, how many, true = cluster around the blood spot instead of anywhere]
	var plan := [["blood", 4, true], ["crack", 6, false], ["rubble", 3, false], ["pebbles", 5, false]]
	for entry in plan:
		var decal := _load_image("res://assets/decals/%s.png" % entry[0])
		var size := decal.get_size()
		for i in int(entry[1]):
			var pos := Vector2i.ZERO
			if entry[2]:
				pos = Vector2i(blood_center + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0)))
			else:
				pos = Vector2i(
					rng.randi_range(0, floor_img.get_width() - size.x),
					rng.randi_range(0, floor_img.get_height() - size.y)
				)
			floor_img.blend_rect(decal, Rect2i(Vector2i.ZERO, size), pos)


## Overridden by the run to build per-room pillars.
func _build_pillars() -> void:
	var pillar_tex := load("res://assets/props/pillar.png") as Texture2D
	for p in [Vector3(-6.6, 0.0, -4.6), Vector3(6.6, 0.0, -4.6), Vector3(-6.6, 0.0, 2.8), Vector3(6.6, 0.0, 2.8)]:
		var s := Sprite3D.new()
		s.texture = pillar_tex
		var pillar := SpriteFactory.stand_sprite(s, pillar_tex.get_height(), true)
		pillar.position = p
		add_child(pillar)


func _build_props() -> void:
	_build_pillars()
	_build_candles_and_haze()


## Candles (their default spots spread to fit the room's size), their spores, and the mist and silt over the room.
func _build_candles_and_haze() -> void:
	var stretch := room_size / Vector2(ROOM_W, ROOM_H)
	var candle_spots := [
		Vector3(-3.6, 0.0, -5.3),
		Vector3(3.6, 0.0, -5.3),
		Vector3(-6.0, 0.0, -1.0),
		Vector3(6.0, 0.0, -1.0),
		Vector3(-1.5, 0.0, 3.2),
	]
	if stretch.x > 1.2:  # a big room gets a second ring of candles nearer its corners
		candle_spots += [Vector3(-6.5, 0.0, 4.2), Vector3(6.5, 0.0, 4.2), Vector3(0.0, 0.0, -2.0)]
	var spots: Array[Vector3] = []
	for spot: Vector3 in candle_spots:
		var at := Vector3(spot.x * stretch.x, 0.0, spot.z * stretch.y)
		if _candle_ok(at):
			spots.append(at)
	spots.append_array(shape_candles)
	var flames: Array[Vector3] = []
	for p in spots:  # a spot above the floor is on a pit's lip: only a small light fits
		var candle := LightProps.make(LightProps.pick("candle", light_rng, p.y > 0.0))
		flames.append(add_light(room_root, candle, p, CANDLE_FORWARD))
	# wall sconces along the north wall, clear of the door in its middle
	var across := [-0.3, 0.3] if room_size.x < 20.0 else [-0.38, -0.16, 0.16, 0.38]
	for f: float in across:
		var x := f * room_size.x
		var z := _north_face(x)
		var id := LightProps.pick("sconce", light_rng)
		if id != "" and is_finite(z):
			var at := Vector3(x, LightProps.sconce_mount(), z)
			flames.append(add_light(room_root, LightProps.make(id), at, SCONCE_FORWARD, false))
	atmo.add_embers(room_root, flames)
	atmo.add_mist(room_root, room_size)
	atmo.add_dust(room_root, room_size)


## Puts a candle or sconce from LightProps at `at` with a flickering light at its flame, `forward` m out toward the
## camera so it lights the sprite's face; returns where the light is.
func add_light(parent: Node3D, prop: Node3D, at: Vector3, forward: float, shadows := true) -> Vector3:
	prop.position = at
	parent.add_child(prop)
	var light := OmniLight3D.new()
	light.position = at + (prop.get_meta("flame") as Vector3) + Vector3(0.0, 0.0, forward)
	light.light_color = Color(1.0, 0.62, 0.28)
	light.shadow_enabled = shadows
	var energy := atmo.style_candle(light) * float(prop.get_meta("energy", 1.0))
	light.light_energy = energy
	candle_base_energy.append(energy)
	parent.add_child(light)
	candle_lights.append(light)
	return light.position


## Where the north wall's face is at `x` (a sconce hangs there); overridden by the run for its masonry, INF = no wall.
func _north_face(_x: float) -> float:
	return -room_size.y / 2.0


func _build_characters() -> void:
	player_sprite = SpriteFactory.make_animated(PLAYER_SHEET)
	player = SpriteFactory.stand_sprite(player_sprite, int(player_sprite.get_meta("frame_h")), true)
	player.position = Vector3(-3.0, 0.0, 2.0)
	add_child(player)
	var player_light := OmniLight3D.new()
	player_light.position = Vector3(0.0, 1.3, 0.7)
	player_light.light_color = Color(0.8, 0.75, 1.0)
	player_light.light_energy = 0.8
	player_light.omni_range = 5.0
	player.add_child(player_light)
	player_sprite.animation_finished.connect(_on_player_animation_finished)

	enemy_sprite = SpriteFactory.make_animated("drowned_thing")
	enemy = SpriteFactory.stand_sprite(enemy_sprite, int(enemy_sprite.get_meta("frame_h")), true)
	enemy.position = Vector3(3.0, 0.0, -1.0)
	enemy_sprite.flip_h = true  # sheet faces right; face the player on the left
	add_child(enemy)
	enemy_glow = OmniLight3D.new()
	enemy_glow.position = Vector3(0.0, 1.3, 0.8)
	enemy_glow.light_color = Color(0.25, 0.85, 0.75)
	enemy_glow.light_energy = 1.1
	enemy_glow.omni_range = 5.5
	enemy_glow.shadow_enabled = true
	enemy.add_child(enemy_glow)
	enemy_sprite.animation_finished.connect(_on_enemy_animation_finished)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = CAM_FOV
	cam.near = 0.5
	cam.far = 90.0
	var target := Vector3(0.0, 0.5, 0.5)
	var tilt := deg_to_rad(CAM_TILT_DEG)
	cam.position = target + Vector3(0.0, sin(tilt), cos(tilt)) * CAM_DISTANCE
	cam.rotation_degrees = Vector3(-CAM_TILT_DEG, 0.0, 0.0)

	# Tilt-shift look: blur what is nearer and farther than the focal band.
	cam_attrs = CameraAttributesPractical.new()
	cam_attrs.dof_blur_far_enabled = true
	cam_attrs.dof_blur_far_distance = 26.0
	cam_attrs.dof_blur_far_transition = 6.0
	cam_attrs.dof_blur_near_enabled = true
	cam_attrs.dof_blur_near_distance = 21.0
	cam_attrs.dof_blur_near_transition = 6.0
	cam_attrs.dof_blur_amount = 0.08
	cam.attributes = cam_attrs
	add_child(cam)
	cam.make_current()


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float strength = 0.6;
void fragment() {
	vec2 uv = UV - 0.5;
	float v = smoothstep(0.35, 0.95, length(uv * vec2(1.0, 0.85)) * 1.25);
	COLOR = vec4(0.0, 0.0, 0.0, v * strength);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	vignette.material = mat
	mat.set_shader_parameter("strength", atmo.vignette_strength())
	layer.add_child(vignette)

	help_label = Label.new()
	var help := help_label
	help.text = (
		"WASD/stick move   J/click/X attack   F1 DoF  F2 fog  F3 candles  F4 vignette  F5 bloom  "
		+ "F6 mood extras  F12 screenshot")
	help.position = Vector2(12.0, 44.0)
	help.modulate = Color(1.0, 1.0, 1.0, 0.55)
	help.add_theme_font_size_override("font_size", 13)
	layer.add_child(help)


# ---------------------------------------------------------------- helpers ---
func _play(sprite: AnimatedSprite3D, anim: StringName) -> void:
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


# ---------------------------------------------------------------- runtime ---
## Per-frame game logic. The Phase 0 scene just animates the demo characters; slice.gd overrides this.
func _tick(delta: float) -> void:
	_update_player(delta)
	_update_enemy(delta)


func _process(delta: float) -> void:
	time += delta
	_tick(delta)
	_update_candles()
	atmo.update(delta)
	if shot_path != "":
		shot_delay -= delta
		if shot_delay <= 0.0:
			_save_screenshot(shot_path)
			get_tree().quit()


func _update_player(delta: float) -> void:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v.length() > 0.1 and not attacking:
		facing = _facing_from(v)
	if Input.is_action_just_pressed("attack") and not attacking:
		attacking = true
		_play_dir(&"attack", true)
	if not attacking:
		_play_dir(&"walk" if v.length() > 0.1 else &"idle")
	player_sprite.flip_h = facing == &"w"
	var speed := MOVE_SPEED * (0.15 if attacking else 1.0)
	var pos := player.position + Vector3(v.x, 0.0, v.y) * speed * delta
	pos.x = clampf(pos.x, -room_size.x / 2.0 + 1.0, room_size.x / 2.0 - 1.0)
	pos.z = clampf(pos.z, -room_size.y / 2.0 + 0.8, room_size.y / 2.0 - 0.8)
	player.position = pos


func _facing_from(v: Vector2) -> StringName:
	# Four-way facing from a 2D direction (screen space: +y is down = south).
	if absf(v.x) >= absf(v.y):
		return &"e" if v.x > 0.0 else &"w"
	return &"s" if v.y > 0.0 else &"n"


## Animation name for the current facing ("walk" -> "walk_s"); west reuses east art.
## Falls back to east art if a direction has no such animation yet.
func _dir_anim(base: StringName) -> StringName:
	var art := &"e" if facing == &"w" else facing
	var name := StringName("%s_%s" % [base, art])
	if player_sprite.sprite_frames.has_animation(name):
		return name
	return StringName("%s_e" % base)


func _play_dir(base: StringName, restart := false) -> void:
	var name := _dir_anim(base)
	if restart:
		player_sprite.play(name)
	else:
		_play(player_sprite, name)


func _update_enemy(delta: float) -> void:
	enemy_attack_timer -= delta
	if enemy_attack_timer <= 0.0 and enemy_sprite.animation != &"attack":
		enemy_sprite.play("attack")
		enemy_attack_timer = 3.0
	# Sheet art faces right, so flip to face a player standing on the left.
	enemy_sprite.flip_h = player.position.x < enemy.position.x
	enemy_glow.light_energy = 1.1 + 0.45 * sin(time * 2.2)


func _update_candles() -> void:
	atmo.flicker(candle_lights, candle_base_energy, noise, time)


func _on_player_animation_finished() -> void:
	if String(player_sprite.animation).begins_with("attack"):
		attacking = false


func _on_enemy_animation_finished() -> void:
	if enemy_sprite.animation == &"attack":
		enemy_sprite.play("idle")


# ------------------------------------------------------------------ debug ---
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F1:
			var on := not cam_attrs.dof_blur_far_enabled
			cam_attrs.dof_blur_far_enabled = on
			cam_attrs.dof_blur_near_enabled = on
		KEY_F2:
			env.volumetric_fog_enabled = not env.volumetric_fog_enabled
		KEY_F3:
			for light in candle_lights:
				light.visible = not light.visible
		KEY_F4:
			vignette.visible = not vignette.visible
		KEY_F5:
			env.glow_enabled = not env.glow_enabled
		KEY_F6:
			atmo.toggle_extras(env)
		KEY_F12:
			var dir := ProjectSettings.globalize_path("user://screenshots")
			DirAccess.make_dir_recursive_absolute(dir)
			_save_screenshot("%s/style_test_%d.png" % [dir, Time.get_ticks_msec()])


func _save_screenshot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("screenshot %s (%s)" % [path, "ok" if err == OK else "error %d" % err])
