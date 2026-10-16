extends RefCounted
## The green detonation flash shared by every seal attack (boss seal hazards, the Drowned Thing's and the
## Matriarch's seal-style melee). A glowing core, an expanding ring (additive and over-bright so the bloom picks them
## up) and a green light, all in the bright green of the seal art. Cleans itself up.

const GLOW := Color(0.38, 0.91, 0.45)  # the bright green of the seal art

static var _core_tex: GradientTexture2D
static var _ring_tex: GradientTexture2D


## Plays the flash on the floor at `at` (world position), `radius` metres across. `parent` is any node in the world.
static func play(parent: Node, at: Vector3, radius: float) -> void:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = Vector3(at.x, 0.0, at.z)
	var core := _glow_disc(holder, _texture(false), radius, 0.7)
	var ring := _glow_disc(holder, _texture(true), radius, 0.9)
	var flash := OmniLight3D.new()
	flash.light_color = GLOW
	flash.light_energy = 14.0
	flash.omni_range = radius * 3.0
	flash.position.y = 0.8
	holder.add_child(flash)
	var tween := holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(core.node, "scale", Vector3(1.15, 1.0, 1.15), 0.28)
	tween.tween_property(core.mat, "albedo_color:a", 0.0, 0.42)
	tween.tween_property(ring.node, "scale", Vector3(1.45, 1.0, 1.45), 0.4)
	tween.tween_property(ring.mat, "albedo_color:a", 0.0, 0.4)
	tween.tween_property(flash, "light_energy", 0.0, 0.4)
	tween.chain().tween_callback(holder.queue_free)


## A flat additive quad on the floor. Returns {node, mat}.
static func _glow_disc(holder: Node3D, tex: Texture2D, radius: float, start_scale: float) -> Dictionary:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * radius * 2.0
	mesh.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = Color(GLOW.r * 2.0, GLOW.g * 2.0, GLOW.b * 2.0, 1.0)  # over-bright so it blooms
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position.y = 0.05
	node.scale = Vector3(start_scale, 1.0, start_scale)
	holder.add_child(node)
	return {"node": node, "mat": mat}


## Soft radial glow (filled), or a thin bright ring near the edge. Built once and shared.
static func _texture(ring: bool) -> GradientTexture2D:
	var cached := _ring_tex if ring else _core_tex
	if cached != null:
		return cached
	var grad := Gradient.new()
	if ring:
		grad.offsets = PackedFloat32Array([0.0, 0.7, 0.88, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	else:
		grad.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	if ring:
		_ring_tex = tex
	else:
		_core_tex = tex
	return tex
