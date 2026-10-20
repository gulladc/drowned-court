extends RefCounted
## The mood pass: darker ambient and moonlight, warm flickering candle pools, a split-toned grade, a wet floor with
## reflective puddles, drifting mist, dust and embers. Every number lives in data/atmosphere.json (missing keys fall
## back to the defaults below), so it can be tuned without touching code.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

var cfg: Dictionary = {}
var _mist_mats: Array[StandardMaterial3D] = []
var _mist_dirs: Array[Vector2] = []
var _extras: Array[Node] = []  # mist and particle nodes, toggled together for A/B comparison
var _extras_on := true
var _lut: Texture2D
var _base: Dictionary = {}  # the room's resting look, which set_madness blends away from


func _init() -> void:
	cfg = SpriteFactory.load_json("res://data/atmosphere.json")


func _v(section: String, key: String, fallback: Variant) -> Variant:
	var s: Dictionary = cfg.get(section, {})
	return s.get(key, fallback)


func _col(section: String, key: String, fallback: Array) -> Color:
	var a: Array = _v(section, key, fallback)
	return Color(float(a[0]), float(a[1]), float(a[2]))


func vignette_strength() -> float:
	return float(cfg.get("vignette", 0.7))


# ------------------------------------------------------------- environment ---
func apply_environment(env: Environment, moon: DirectionalLight3D) -> void:
	env.ambient_light_color = _col("ambient", "color", [0.14, 0.14, 0.24])
	env.ambient_light_energy = float(_v("ambient", "energy", 0.36))
	moon.light_color = _col("moon", "color", [0.4, 0.5, 0.9])
	moon.light_energy = float(_v("moon", "energy", 0.2))
	env.volumetric_fog_density = float(_v("fog", "density", 0.045))
	env.volumetric_fog_albedo = _col("fog", "albedo", [0.5, 0.58, 0.72])
	env.adjustment_contrast = float(_v("grade", "contrast", 1.12))
	env.adjustment_saturation = float(_v("grade", "saturation", 0.9))
	env.adjustment_brightness = float(_v("grade", "brightness", 1.0))
	env.tonemap_exposure = float(_v("grade", "exposure", 1.0))
	var tone := float(_v("grade", "split_tone", 0.5))
	if tone > 0.0:
		_lut = _grade_lut(tone)
		env.adjustment_color_correction = _lut
	# Screen-space reflections: the puddles (low roughness) mirror candle flames and sprites.
	env.ssr_enabled = bool(_v("wet_floor", "ssr", true))
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	_base = {
		"fog": env.volumetric_fog_density, "fog_color": env.volumetric_fog_albedo,
		"sat": env.adjustment_saturation, "contrast": env.adjustment_contrast,
		"ambient": env.ambient_light_color,
	}


## Pushes the look toward the sickly, drowned one as sanity falls. `m` is madness 0..1 and `pres` is the
## "presentation" block of data/sanity.json. m = 0 restores the resting look exactly.
func set_madness(env: Environment, m: float, pres: Dictionary) -> void:
	if _base.is_empty():
		return
	env.volumetric_fog_density = float(_base["fog"]) + m * float(pres.get("fog_density", 0.0))
	env.volumetric_fog_albedo = (_base["fog_color"] as Color).lerp(_color_of(pres, "fog_color"), m)
	env.adjustment_saturation = maxf(float(_base["sat"]) + m * float(pres.get("saturation", 0.0)), 0.0)
	env.adjustment_contrast = float(_base["contrast"]) + m * float(pres.get("contrast", 0.0))
	env.ambient_light_color = (_base["ambient"] as Color).lerp(_color_of(pres, "ambient_color"), m)


## Vignette strength at madness `m`.
func vignette_for(m: float, pres: Dictionary) -> float:
	return vignette_strength() + m * float(pres.get("vignette", 0.0))


func _color_of(section: Dictionary, key: String) -> Color:
	var a: Array = section.get(key, [0.5, 0.5, 0.5])
	return Color(float(a[0]), float(a[1]), float(a[2]))


## Per-channel tone curves: shadows lean cold teal, highlights lean warm. `strength` 0 is the identity.
func _grade_lut(strength: float) -> GradientTexture1D:
	var stops := [
		[0.0, Color(0.0, 0.025, 0.055)],
		[0.35, Color(0.3, 0.34, 0.4)],
		[0.75, Color(0.78, 0.76, 0.72)],
		[1.0, Color(1.0, 0.96, 0.9)],
	]
	var grad := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for s: Array in stops:
		var t := float(s[0])
		offsets.append(t)
		colors.append(Color(t, t, t).lerp(s[1] as Color, clampf(strength, 0.0, 1.0)))
	grad.offsets = offsets
	grad.colors = colors
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 256
	return tex


## Candle lights get the configured pool size, falloff and fog glow.
func style_candle(light: OmniLight3D) -> float:
	light.light_energy = float(_v("candle", "energy", 2.5))
	light.omni_range = float(_v("candle", "range", 7.5))
	light.omni_attenuation = float(_v("candle", "attenuation", 1.35))
	light.light_volumetric_fog_energy = float(_v("candle", "fog_energy", 2.2))
	return light.light_energy


## Candle flicker: fast noise plus an occasional slower gutter where the flame dips.
func flicker(lights: Array[OmniLight3D], base: Array[float], noise: FastNoiseLite, time: float) -> void:
	var amount := float(_v("candle", "flicker", 0.25))
	for i in lights.size():
		var fast := noise.get_noise_1d(time * 60.0 + i * 100.0)
		var slow := noise.get_noise_1d(time * 14.0 + i * 37.0 + 500.0)
		var gutter := maxf(0.0, slow - 0.4) * 1.3
		lights[i].light_energy = base[i] * maxf(0.2, 1.0 + amount * fast - gutter * amount * 2.0)


# ------------------------------------------------------------- wet floor ---
## Darkens and cools puddle patches in `floor_img` (in place) and returns the matching roughness map: dry stone is
## rough, puddles are glossy. Hard-edged blobs keep the pixel-art look.
func wet_floor(floor_img: Image) -> Image:
	var w := floor_img.get_width()
	var h := floor_img.get_height()
	var coverage := float(_v("wet_floor", "coverage", 0.2))
	var darken := float(_v("wet_floor", "darken", 0.5))
	var puddle_rough := float(_v("wet_floor", "roughness", 0.06))
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = float(_v("wet_floor", "scale", 0.005))
	noise.fractal_octaves = 1
	var threshold := 0.55 - coverage * 1.9
	var wet := PackedByteArray()
	wet.resize(w * h)
	for y in h:
		for x in w:
			wet[y * w + x] = 1 if noise.get_noise_2d(float(x), float(y)) > threshold else 0
	_drop_small_puddles(wet, w, h, int(_v("wet_floor", "min_area", 3000)))
	var rough := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var dry := 0.85
	var deep := Color(0.04, 0.07, 0.13)
	for y in h:
		for x in w:
			if wet[y * w + x] == 0:
				rough.set_pixel(x, y, Color(dry, dry, dry))
				continue
			var edge := (
				x == 0 or y == 0 or x == w - 1 or y == h - 1
				or wet[y * w + x - 1] == 0 or wet[y * w + x + 1] == 0
				or wet[(y - 1) * w + x] == 0 or wet[(y + 1) * w + x] == 0
			)
			var c := floor_img.get_pixel(x, y)
			var amount := darken * (0.4 if edge else 1.0)  # a lighter damp rim around each puddle
			floor_img.set_pixel(x, y, c.lerp(deep, amount))
			var r := dry if edge else puddle_rough
			rough.set_pixel(x, y, Color(r, r, r))
	return rough


## Clears every puddle smaller than `min_area` pixels (1 m^2 is about 1000), so only broad pools remain, like water
## collecting in the low spots of a floor.
func _drop_small_puddles(wet: PackedByteArray, w: int, h: int, min_area: int) -> void:
	var seen := PackedByteArray()
	seen.resize(w * h)
	for start in w * h:
		if wet[start] == 0 or seen[start] == 1:
			continue
		var blob: Array[int] = [start]
		seen[start] = 1
		var i := 0
		while i < blob.size():
			var idx := blob[i]
			i += 1
			var x := idx % w
			var y := idx / w
			for n in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
				var nv: Vector2i = n
				if nv.x < 0 or nv.y < 0 or nv.x >= w or nv.y >= h:
					continue
				var ni := nv.y * w + nv.x
				if wet[ni] == 1 and seen[ni] == 0:
					seen[ni] = 1
					blob.append(ni)
		if blob.size() < min_area:
			for idx in blob:
				wet[idx] = 0


# --------------------------------------------------- mist, dust and embers ---
func add_mist(parent: Node3D, room: Vector2) -> void:
	var layers := int(_v("mist", "layers", 2))
	var alpha := float(_v("mist", "alpha", 0.14))
	var color := _col("mist", "color", [0.5, 0.58, 0.72])
	var speed := float(_v("mist", "speed", 0.012))
	var height := float(_v("mist", "height", 0.35))
	for i in layers:
		var noise := FastNoiseLite.new()
		noise.seed = 11 + i * 7
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012 + 0.006 * float(i)
		noise.fractal_octaves = 3
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.35, 0.78])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1)])
		var tex := NoiseTexture2D.new()
		tex.noise = noise
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.color_ramp = ramp
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		mat.albedo_color = Color(color.r, color.g, color.b, alpha)
		mat.emission_enabled = true  # lit by its own glow so it reads as pale haze, not dark smoke
		mat.emission = color * 0.35
		mat.roughness = 1.0
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.uv1_scale = Vector3(1.5, 1.5, 1.0)
		var quad := QuadMesh.new()
		quad.size = room + Vector2(10.0, 10.0)
		quad.orientation = PlaneMesh.FACE_Y
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = Vector3(0.0, height + 0.3 * float(i), 0.0)
		parent.add_child(node)
		_extras.append(node)
		_mist_mats.append(mat)
		var dir := Vector2(1.0, 0.4) if i % 2 == 0 else Vector2(-0.7, -0.5)
		_mist_dirs.append(dir.normalized() * speed)


func add_dust(parent: Node3D, room: Vector2) -> void:
	var material := ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.emission_box_extents = Vector3(room.x / 2.0, 1.4, room.y / 2.0)
	material.direction = Vector3(0.3, 0.1, 0.1)
	material.spread = 180.0
	material.initial_velocity_min = 0.03
	material.initial_velocity_max = 0.18
	material.gravity = Vector3.ZERO
	material.turbulence_enabled = true
	material.turbulence_noise_strength = 0.35
	material.turbulence_noise_scale = 5.0
	material.scale_min = 0.6
	material.scale_max = 1.4
	# Silt hanging in dark water: pale teal motes, not dust.
	var silt := _col("dust", "color", [0.55, 0.85, 0.8])
	material.color_ramp = _fade_ramp(
		Color(silt, 0.0), Color(silt, 0.5), Color(silt, 0.0))
	var p := _particles(material, int(_v("dust", "amount", 90)), 9.0, Color(1, 1, 1, 1), false)
	p.position = Vector3(0.0, 1.5, 0.0)
	p.visibility_aabb = AABB(
		Vector3(-room.x / 2.0 - 2.0, -2.0, -room.y / 2.0 - 2.0), Vector3(room.x + 4.0, 6.0, room.y + 4.0))
	parent.add_child(p)
	_extras.append(p)


## Green spores drifting up off each flame. `flame_positions` are world positions of the flames.
func add_embers(parent: Node3D, flame_positions: Array[Vector3]) -> void:
	var material := ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	material.emission_sphere_radius = 0.06
	material.direction = Vector3(0.0, 1.0, 0.0)
	material.spread = 28.0
	material.initial_velocity_min = 0.2
	material.initial_velocity_max = 0.55
	material.gravity = Vector3(0.0, 0.15, 0.0)
	material.turbulence_enabled = true
	material.turbulence_noise_strength = 0.5
	material.scale_min = 0.5
	material.scale_max = 1.0
	# Sickly green spores lifting off the flames, not sparks.
	var spore := _col("embers", "color", [0.45, 0.95, 0.7])
	material.color_ramp = _fade_ramp(
		Color(spore, 1.0), Color(spore.lerp(Color(0.2, 0.6, 0.5), 0.5), 0.7), Color(0.1, 0.3, 0.3, 0.0))
	var count := int(_v("embers", "per_candle", 6))
	for pos in flame_positions:
		var p := _particles(material, count, 2.4, Color(1.4, 1.8, 1.5, 1.0), true)
		p.position = pos
		p.visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 5.0, 4.0))
		parent.add_child(p)
		_extras.append(p)


func _fade_ramp(a: Color, b: Color, c: Color) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([a, b, c])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	return tex


func _particles(
	material: ParticleProcessMaterial, amount: int, lifetime: float, tint: Color, additive: bool
) -> GPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)  # about 1.5 px at 32 px per metre: a crisp pixel speck
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = tint
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = mat
	var p := GPUParticles3D.new()
	p.process_material = material
	p.draw_pass_1 = quad
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime  # already populated when the room appears
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# ----------------------------------------------------------------- runtime ---
func update(delta: float) -> void:
	for i in _mist_mats.size():
		var d := _mist_dirs[i]
		_mist_mats[i].uv1_offset += Vector3(d.x, d.y, 0.0) * delta


## Forgets the haze of a room that has been torn down (a run room rebuilt at another size).
func forget_room() -> void:
	_mist_mats.clear()
	_mist_dirs.clear()
	_extras = _extras.filter(func(n: Node) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion())


## Debug (F6): switch the mist, dust, embers and grade off and on to compare.
func toggle_extras(env: Environment) -> void:
	_extras_on = not _extras_on
	for node in _extras:
		(node as Node3D).visible = _extras_on
	env.adjustment_color_correction = _lut if _extras_on else null
