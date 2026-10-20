extends Node3D
## The open Manor's floor plan (data/manor_layout.json): areas that flow into each other through openings, and stairs
## that lead elsewhere (the Crypt, the cellar). Builds a one-metre walkable grid from the rects, then the floor and the
## walls from it: every blocked cell next to floor becomes a wall block. Walls between rooms stand full height and
## solid, and fade to a dither while you are in a room whose floor they hide, so from the tilted camera you always see
## the room you are in and only part of the next (update_fade). Outer walls are only as tall as the blocked ground
## north of them allows, so they never hide floor (outer north walls stand full height, the south edge is a knee-high
## cut-away).
## Each area can name its own floor and wall art (tools/make_manor_assets.py tilesets, mixed at random per tile); art
## that is not there yet falls back to the stone floor and brick wall.
## manor.gd asks it for collision, triggers and which area you are in.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const TILE_PX := 32
const TILESETS := "res://assets/tiles/manor/%s"
const BEAMS := "res://assets/props/manor/fallen_beams.png"
const WINDOW := "res://assets/props/manor/window.png"
const RAY_SHADER := "res://assets/shaders/light_ray.gdshader"
const WINDOW_SILL := 1.4  # metres from the floor to the bottom of a window
const RAY_DIR := Vector3(0.16, -0.7, 0.7)  # light falls in from the north, high up, toward the camera
const RAY_COLOR := Color(1.0, 0.34, 0.3)
# The sheets of one shaft: [x offset, width at the window, width on the floor, strength].
const RAY_SHEETS := [[-0.2, 0.5, 1.5, 0.16], [0.0, 0.8, 2.2, 0.12], [0.22, 0.45, 1.3, 0.18]]
const MARGIN := 2  # cells of blocked ground kept around the plan, so the outer walls have room
const WALL_MAX := 4.0
const WALL_MIN := 0.5
const HIDE_RATIO := 1.19  # tan(50 deg): a wall h tall hides h / 1.19 of floor behind it from the camera
const HIDE_CELLS := 4  # floor up to this many cells north of a full-height wall is hidden by it
const FADED_ALPHA := 0.15  # a wall hiding the floor of the room you are in, dithered (alpha hash)
const FADE_SPEED := 3.0
const STEP_DEPTH := 0.5
const STEP_DROP := 0.22

var layout: Dictionary
var origin := Vector2i.ZERO  # world cell of grid index (0, 0)
var size := Vector2i.ZERO
var _open := PackedByteArray()  # 1 where the hero may stand
var _floor := PackedByteArray()  # 1 where there is floor to see: open cells plus sealed rooms and blocked openings
var _stair := PackedByteArray()  # 1 on stair cells: their floor is cut away to show the steps going down
var _fade_groups: Array[Dictionary] = []  # {areas: Array[String], mats: [wall, cap], alpha}: walls hiding those areas
var _wall_mats := {}  # wall art name -> material (the fallback brick under "")


func setup(p_layout: Dictionary) -> void:
	layout = p_layout
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for r in _all_rects():
		lo = Vector2i(mini(lo.x, r.position.x), mini(lo.y, r.position.y))
		hi = Vector2i(maxi(hi.x, r.end.x), maxi(hi.y, r.end.y))
	origin = lo - Vector2i(MARGIN, MARGIN)
	size = hi - lo + Vector2i(MARGIN, MARGIN) * 2
	_open.resize(size.x * size.y)
	_floor.resize(size.x * size.y)
	_stair.resize(size.x * size.y)
	for area: Dictionary in layout["areas"]:
		_fill(_floor, _rect(area["rect"]))
		if not _is_sealed(str(area["id"])):
			_fill(_open, _rect(area["rect"]))
	for o: Dictionary in layout["openings"]:
		_fill(_floor, _rect(o["rect"]))
		if not o.has("blocked"):
			_fill(_open, _rect(o["rect"]))
	for s: Dictionary in layout["stairs"]:
		_fill(_open, _rect(s["rect"]))
		_fill(_floor, _rect(s["rect"]))
		_fill(_stair, _stair_cells(s))


# -------------------------------------------------------------------- queries ---
## The world rectangle the plan covers (walls included), for the camera and the mist.
func bounds() -> Rect2:
	return Rect2(Vector2(origin), Vector2(size))


func is_open_at(x: float, z: float) -> bool:
	return _cell_on(_open, Vector2i(floori(x), floori(z)))


## True when a circle of `radius` at `p` touches no blocked cell.
func circle_clear(p: Vector3, radius: float) -> bool:
	for cz in range(floori(p.z - radius), floori(p.z + radius) + 1):
		for cx in range(floori(p.x - radius), floori(p.x + radius) + 1):
			if not _cell_on(_open, Vector2i(cx, cz)):
				return false
	return true


## The area (layout entry) containing `p`, or an empty dictionary in an opening or on stairs.
func area_at(p: Vector3) -> Dictionary:
	for area: Dictionary in layout["areas"]:
		if Rect2(_rect(area["rect"])).has_point(Vector2(p.x, p.z)):
			return area
	return {}


## The stairs whose trigger `p` stands in, or an empty dictionary.
func stairs_at(p: Vector3) -> Dictionary:
	for s: Dictionary in layout["stairs"]:
		if Rect2(_rect(s["trigger"])).has_point(Vector2(p.x, p.z)):
			return s
	return {}


func stairs(id: String) -> Dictionary:
	for s: Dictionary in layout["stairs"]:
		if str(s["id"]) == id:
			return s
	return {}


# ------------------------------------------------------------------- building ---
## Floor (one textured plane, each area in its own art, cut away where nothing walkable is), walls, stairs and
## barricades. `floor_tile` and `wall_mat` stand in for art that has not been made yet.
func build(floor_tile: Image, wall_mat: StandardMaterial3D, wet_floor: Callable) -> void:
	var img := Image.create(size.x * TILE_PX, size.y * TILE_PX, false, Image.FORMAT_RGBA8)
	var fills := {}  # floor art name -> the whole floor in that art
	var cell_px := Vector2i(TILE_PX, TILE_PX)
	for gy in size.y:
		for gx in size.x:
			var art := _floor_art(origin + Vector2i(gx, gy))
			if not fills.has(art):
				fills[art] = _floor_fill(art, floor_tile, img.get_size())
			img.blit_rect(fills[art], Rect2i(Vector2i(gx, gy) * TILE_PX, cell_px), Vector2i(gx, gy) * TILE_PX)
	var rough: Image = wet_floor.call(img)
	var clear := Image.create(TILE_PX, TILE_PX, false, Image.FORMAT_RGBA8)  # all zero: transparent
	_wall_mats[""] = wall_mat
	for gy in size.y:
		for gx in size.x:
			var i := gy * size.x + gx
			if _floor[i] == 0 or _stair[i] == 1:
				img.blit_rect(clear, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(gx, gy) * TILE_PX)
			elif _open[i] == 0:
				_darken(img, Rect2i(Vector2i(gx, gy) * TILE_PX, Vector2i(TILE_PX, TILE_PX)))  # a sealed room
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 1.0
	mat.roughness_texture = ImageTexture.create_from_image(rough)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var plane := PlaneMesh.new()
	plane.size = Vector2(size)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = plane
	floor_node.material_override = mat
	floor_node.position = Vector3(bounds().get_center().x, 0.0, bounds().get_center().y)
	add_child(floor_node)
	_build_walls()
	_build_windows()
	for s: Dictionary in layout["stairs"]:
		_build_steps(s, wall_mat)
	for o: Dictionary in layout["openings"]:
		if o.has("blocked"):
			_build_barricade(_rect(o["rect"]), str(o["blocked"]))


## Fades the walls that hide the floor of `area_id` (the room the hero is in) and brings the others back.
func update_fade(area_id: String, delta: float) -> void:
	for g in _fade_groups:
		var want := FADED_ALPHA if (g["areas"] as Array).has(area_id) else 1.0
		var a := move_toward(float(g["alpha"]), want, FADE_SPEED * delta)
		if is_equal_approx(a, float(g["alpha"])):
			continue
		g["alpha"] = a
		for m: StandardMaterial3D in g["mats"]:
			m.albedo_color.a = a


## Snaps every wall to its faded or solid state at once (on arriving).
func snap_fade(area_id: String) -> void:
	update_fade(area_id, 999.0)


## The areas whose floor this full-height wall would hide (empty for outer walls, which are cut down instead).
func hidden_areas(cell: Vector2i) -> Array[String]:
	var out: Array[String] = []
	if not (_cell_on(_floor, cell + Vector2i(0, 1)) or _cell_on(_floor, cell + Vector2i(0, 2))):
		return out  # nothing on its south side: an outer wall
	for k in range(1, HIDE_CELLS + 1):
		var c := cell - Vector2i(0, k)
		if _cell_on(_floor, c):
			for id in _areas_of(c):
				if not out.has(id):
					out.append(id)
	out.sort()
	return out


## A tileset strip from tools/make_manor_assets.py: {img, w, h, count}, or empty when that art is not made yet.
static func load_tileset(art: String) -> Dictionary:
	var json_path := (TILESETS % art) + ".json"
	if art.is_empty() or not FileAccess.file_exists(json_path):
		return {}
	var meta := SpriteFactory.load_json(json_path)
	var img := (load(TILESETS % str(meta["image"])) as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	return {"img": img, "w": int(meta["tile_w"]), "h": int(meta["tile_h"]), "count": int(meta["count"])}


## An image of `px` covered in the tileset's variants picked at random (the same every time for the same seed).
static func scatter(ts: Dictionary, px: Vector2i, seed_value: int) -> Image:
	var out := Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var w: int = ts["w"]
	var h: int = ts["h"]
	for y in range(0, px.y, h):
		for x in range(0, px.x, w):
			var k := rng.randi_range(0, int(ts["count"]) - 1)
			out.blit_rect(ts["img"], Rect2i(k * w, 0, w, h), Vector2i(x, y))
	return out


## A world-mapped material from a tileset, 32 px to the metre (walls: x and z across, y up; tops: x and z).
static func tileset_material(ts: Dictionary, top: bool) -> StandardMaterial3D:
	var w: int = ts["w"]
	var h: int = ts["h"]
	var img := scatter(ts, Vector2i(w * 4, h * (4 if top else 8)), 7)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	var u := float(TILE_PX) / img.get_width()
	var v := float(TILE_PX) / img.get_height()
	mat.uv1_scale = Vector3(u, v, v) if top else Vector3(u, v, u)
	mat.roughness = 0.9
	return mat


## Which floor art a cell gets: its area's, or the plan's own (openings, stairs, the hall).
func _floor_art(cell: Vector2i) -> String:
	for a: Dictionary in layout["areas"]:
		if _rect(a["rect"]).has_point(cell):
			return str(a.get("floor", layout.get("floor", "")))
	return str(layout.get("floor", ""))


func _floor_fill(art: String, fallback: Image, px: Vector2i) -> Image:
	var ts := load_tileset(art)
	if not ts.is_empty():
		return scatter(ts, px, hash(art))
	var out := Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	for y in range(0, px.y, fallback.get_height()):
		for x in range(0, px.x, fallback.get_width()):
			out.blit_rect(fallback, Rect2i(Vector2i.ZERO, fallback.get_size()), Vector2i(x, y))
	return out


## The wall art for a wall cell: the art of the one area it borders when that area has its own (the Library's
## panelling), else the plan's.
func _wall_art(cell: Vector2i) -> String:
	var plan := str(layout.get("wall", ""))
	var found := ""
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var c: Vector2i = cell + Vector2i(dx, dz)
			if not _cell_on(_floor, c):
				continue
			var art := plan
			for a: Dictionary in layout["areas"]:
				if _rect(a["rect"]).has_point(c):
					art = str(a.get("wall", plan))
			if found != "" and found != art:
				return plan
			found = art
	return found if found != "" else plan


func _wall_material(art: String) -> StandardMaterial3D:
	if not _wall_mats.has(art):
		var ts := load_tileset(art)
		_wall_mats[art] = tileset_material(ts, false) if not ts.is_empty() else _wall_mats[""]
	return _wall_mats[art]


func _cap_material() -> StandardMaterial3D:
	var ts := load_tileset(str(layout.get("wall_top", "")))
	if not ts.is_empty():
		return tileset_material(ts, true)
	var cap_mat := StandardMaterial3D.new()  # a pale stone cap, so the tops of the walls read as walls
	cap_mat.albedo_color = Color(0.3, 0.28, 0.34)
	cap_mat.emission_enabled = true
	cap_mat.emission = Color(0.07, 0.06, 0.09)
	cap_mat.roughness = 0.95
	return cap_mat


func _build_walls() -> void:
	var cap_mat := _cap_material()
	var cap := BoxMesh.new()
	cap.size = Vector3(1.0, 0.08, 1.0)
	var groups := {}  # sorted hidden area ids joined -> index into _fade_groups
	for gy in size.y:
		for gx in size.x:
			var cell := origin + Vector2i(gx, gy)
			if _cell_on(_floor, cell) or not _touches_floor(cell):
				continue
			var wall_mat := _wall_material(_wall_art(cell))
			var mats: Array = [wall_mat, cap_mat]
			var h := clampf(float(_blocked_run_north(cell)) * HIDE_RATIO, WALL_MIN, WALL_MAX)
			var hides := hidden_areas(cell)
			if not hides.is_empty():  # between rooms: full height, fading with the room it hides
				h = WALL_MAX
				var key := "%d|%s" % [wall_mat.get_instance_id(), ",".join(hides)]
				if not groups.has(key):
					groups[key] = _fade_groups.size()
					_fade_groups.append({"areas": hides, "mats": [_fadeable(wall_mat), _fadeable(cap_mat)], "alpha": 1.0})
				mats = _fade_groups[groups[key]]["mats"]
			var box := BoxMesh.new()
			box.size = Vector3(1.0, h, 1.0)
			var node := MeshInstance3D.new()
			node.mesh = box
			node.material_override = mats[0]
			node.position = Vector3(cell.x + 0.5, h / 2.0, cell.y + 0.5)
			add_child(node)
			var top := MeshInstance3D.new()
			top.mesh = cap
			top.material_override = mats[1]
			top.position = Vector3(cell.x + 0.5, h + 0.04, cell.y + 0.5)
			add_child(top)


## A copy of `mat` that can fade: alpha hash dithers it (pixel-art friendly, no sorting trouble) while staying solid
## at alpha 1.
func _fadeable(mat: StandardMaterial3D) -> StandardMaterial3D:
	var m := mat.duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	return m


## The areas a floor cell belongs to: its area, or for an opening or stair cell the areas right beside it.
func _areas_of(cell: Vector2i) -> Array[String]:
	var out: Array[String] = []
	for grow in [0, 1]:
		for a: Dictionary in layout["areas"]:
			if _rect(a["rect"]).grow(grow).has_point(cell):
				out.append(str(a["id"]))
		if not out.is_empty():
			return out
	return out


## Steps going down from the hall's floor into the dark, across the stair rect in its "down" direction.
func _build_steps(s: Dictionary, mat: StandardMaterial3D) -> void:
	var cells := _stair_cells(s)
	var east := str(s["down"]) == "east"
	var length := cells.size.x if east else cells.size.y
	var width := cells.size.y if east else cells.size.x
	for k in int(length / STEP_DEPTH):
		var top := -STEP_DROP * float(k + 1)
		var box := BoxMesh.new()
		box.size = Vector3(STEP_DEPTH, 1.0, width) if east else Vector3(width, 1.0, STEP_DEPTH)
		var node := MeshInstance3D.new()
		node.mesh = box
		node.material_override = mat
		var along := STEP_DEPTH * (float(k) + 0.5)
		if east:
			node.position = Vector3(cells.position.x + along, top - 0.5, cells.get_center().y)
		else:
			node.position = Vector3(cells.get_center().x, top - 0.5, cells.end.y - along)
		add_child(node)
	var color := Color(0.75, 0.6, 1.0) if str(s["id"]) == "cellar" else Color(0.7, 0.85, 0.8)
	var glow := OmniLight3D.new()  # light rising from below, so the steps can be seen going down
	glow.light_color = color
	glow.light_energy = 2.5
	glow.omni_range = 5.0
	var far := Vector2(cells.end.x - 0.5, cells.get_center().y) if east else Vector2(
		cells.get_center().x, cells.position.y + 0.5)
	glow.position = Vector3(far.x, 0.2, far.y)
	add_child(glow)
	var label := _label(str(s["label"]), color)
	var entry := Vector2(cells.position.x - 0.6, cells.get_center().y) if east else Vector2(
		cells.get_center().x, cells.end.y + 0.4)
	label.position = Vector3(entry.x, 0.3, entry.y)


## Windows set into north walls ("windows": [x, z] with z the floor's north edge), each with a red shaft of light
## falling through it onto the floor: additive sheets for the shaft, a spotlight for the pool and the fog.
func _build_windows() -> void:
	if not layout.has("windows") or not ResourceLoader.exists(WINDOW):
		return
	var tex := load(WINDOW) as Texture2D
	var tall := tex.get_height() / float(TILE_PX)
	var shader := load(RAY_SHADER) as Shader
	var dir := RAY_DIR.normalized()
	for w: Array in layout["windows"]:
		var x := float(w[0])
		var z := float(w[1])
		var glass := Sprite3D.new()
		glass.texture = tex
		glass.pixel_size = 1.0 / TILE_PX
		glass.shaded = false
		glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		glass.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		glass.position = Vector3(x, WINDOW_SILL + tall / 2.0, z + 0.02)
		add_child(glass)
		var start := Vector3(x, WINDOW_SILL + tall * 0.55, z + 0.05)
		for i in RAY_SHEETS.size():
			var sheet: Array = RAY_SHEETS[i]
			var ray := _ray_mesh(start + Vector3(float(sheet[0]), 0.0, 0.0), dir, float(sheet[1]), float(sheet[2]))
			_add_ray(ray, float(sheet[3]), shader, i + x)
		var spot := SpotLight3D.new()
		spot.light_color = RAY_COLOR
		spot.light_energy = 5.0
		spot.light_volumetric_fog_energy = 3.0
		spot.spot_range = 8.0
		spot.spot_angle = 20.0
		spot.spot_attenuation = 0.8
		spot.position = start + dir * 0.3
		spot.basis = Basis.looking_at(dir, Vector3.UP)
		add_child(spot)


## One sheet of a light shaft from `start` along `dir` down to the floor, widening as it falls, facing the camera as
## far as it can. UV.y is 0 at the window and 1 on the floor.
func _ray_mesh(start: Vector3, dir: Vector3, top_w: float, floor_w: float) -> ArrayMesh:
	var end := start + dir * (start.y / -dir.y)
	var up := -dir
	var across := (Vector3.RIGHT - up * up.x).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [
		[start - across * top_w / 2.0, Vector2(0.0, 0.0)], [start + across * top_w / 2.0, Vector2(1.0, 0.0)],
		[end + across * floor_w / 2.0, Vector2(1.0, 1.0)], [end - across * floor_w / 2.0, Vector2(0.0, 1.0)]]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(corners[k][1])
		st.add_vertex(corners[k][0])
	return st.commit()


func _add_ray(mesh: ArrayMesh, strength: float, shader: Shader, seed_value: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", RAY_COLOR)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("seed", seed_value * 0.37)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## A heap of fallen beams across a sealed opening, with the name of what lies beyond.
func _build_barricade(r: Rect2i, text: String) -> void:
	var label := _label(text, Color(0.6, 0.6, 0.66))
	label.position = Vector3(r.position.x - 1.6, 0.3, r.get_center().y)
	if ResourceLoader.exists(BEAMS):
		var tex := load(BEAMS) as Texture2D
		for k in r.size.y:  # a heap per cell along the opening, staggered
			var heap := SpriteFactory.upright(tex, 1.3)
			heap.position = Vector3(r.get_center().x + (0.25 if k % 2 == 0 else -0.25), 0.0, r.position.y + k + 0.6)
			add_child(heap)
		return
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.33, 0.24, 0.17)
	wood.roughness = 0.95
	for i in 4:
		var beam := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.25, 0.25, float(r.size.y) + 0.8)
		beam.mesh = mesh
		beam.material_override = wood
		beam.position = Vector3(r.get_center().x + (float(i % 2) - 0.5) * 0.4, 0.2 + 0.28 * float(i), r.get_center().y)
		beam.rotation_degrees = Vector3(12.0 * (1.0 if i % 2 == 0 else -1.0), 0.0, 8.0 * float(i - 2))
		add_child(beam)


func _label(text: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 36
	label.pixel_size = 0.01
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	add_child(label)
	return label


# -------------------------------------------------------------------- helpers ---
func _all_rects() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for key in ["areas", "openings", "stairs"]:
		for entry: Dictionary in layout[key]:
			out.append(_rect(entry["rect"]))
	return out


func _rect(r: Array) -> Rect2i:
	return Rect2i(int(r[0]), int(r[1]), int(r[2]) - int(r[0]), int(r[3]) - int(r[1]))


## An area without a room behind it yet (the Servants' quarters) is drawn but sealed: walls only.
func _is_sealed(id: String) -> bool:
	for area: Dictionary in layout["areas"]:
		if str(area["id"]) == id:
			return id != "hall" and not area.has("room")
	return false


## The cells that are steps: the whole stair rect (it starts where the hall's floor ends).
func _stair_cells(s: Dictionary) -> Rect2i:
	return _rect(s["rect"])


func _fill(grid: PackedByteArray, r: Rect2i) -> void:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var g := Vector2i(x, z) - origin
			if g.x >= 0 and g.y >= 0 and g.x < size.x and g.y < size.y:
				grid[g.y * size.x + g.x] = 1


func _cell_on(grid: PackedByteArray, cell: Vector2i) -> bool:
	var g := cell - origin
	if g.x < 0 or g.y < 0 or g.x >= size.x or g.y >= size.y:
		return false
	return grid[g.y * size.x + g.x] == 1


func _touches_floor(cell: Vector2i) -> bool:
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if _cell_on(_floor, cell + Vector2i(dx, dz)):
				return true
	return false


func _darken(img: Image, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * 0.45, c.g * 0.42, c.b * 0.45, c.a))


## How many blocked cells lie straight north of this one before floor (or the edge of the plan, counted as far).
func _blocked_run_north(cell: Vector2i) -> int:
	var n := 0
	var c := cell + Vector2i(0, -1)
	while c.y >= origin.y:
		if _cell_on(_floor, c):
			return n
		n += 1
		c.y -= 1
	return 99
