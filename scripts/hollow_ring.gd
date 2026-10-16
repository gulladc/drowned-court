extends Node3D
## The rune circle an echo steps out of: plays the "spawn" strip when it appears, holds the last frame while the
## echo winds up, then the "vanish" strip once the echo has gone. Art: assets/vfx/hollow_ring_*.png (Pixel Lab).

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const SIZE := 2.6  # metres across the frame

var _mat: StandardMaterial3D
var _tex := {}
var _meta := {}
var _clip := "spawn"
var _age := 0.0
var _vanishing := false
var _fade_in := 0.0


func _ready() -> void:
	for clip: String in ["spawn", "vanish"]:
		_meta[clip] = SpriteFactory.load_json("res://assets/vfx/hollow_ring_%s.json" % clip)
		_tex[clip] = load("res://assets/vfx/hollow_ring_%s.png" % clip) as Texture2D
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	quad.orientation = PlaneMesh.FACE_Y
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.emission_enabled = true
	_mat.emission_energy_multiplier = 0.9
	_mat.render_priority = 2
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position.y = 0.04
	add_child(mesh)
	_apply(0)


func vanish() -> void:
	if not _vanishing:
		_vanishing = true
		_clip = "vanish"
		_age = 0.0


func _process(delta: float) -> void:
	_age += delta
	_fade_in = minf(_fade_in + delta / 0.2, 1.0)
	var meta: Dictionary = _meta[_clip]
	var n := int(meta["frames"])
	var idx := int(_age * float(meta["fps"]))
	if _vanishing and idx >= n:
		queue_free()
		return
	_apply(mini(idx, n - 1))


func _apply(idx: int) -> void:
	var meta: Dictionary = _meta[_clip]
	var n := int(meta["frames"])
	_mat.albedo_texture = _tex[_clip]
	_mat.emission_texture = _tex[_clip]
	_mat.uv1_scale = Vector3(1.0 / n, 1.0, 1.0)
	_mat.uv1_offset.x = float(idx) / float(n)
	_mat.albedo_color = Color(1.0, 1.0, 1.0, _fade_in)
