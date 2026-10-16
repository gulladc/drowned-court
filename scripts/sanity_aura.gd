extends Node3D
## A soft pulsing glow on the floor under the hero (with a small light) that shows which sanity state is active.
## Strength 0 hides it. Child of the hero, so it follows the feet.

var _color := Color.WHITE
var _target := 0.0
var _shown := 0.0
var _t := 0.0
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _quad: MeshInstance3D


func _ready() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 2.4
	mesh.orientation = PlaneMesh.FACE_Y
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_texture = tex
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.position.y = 0.05
	add_child(_quad)
	_light = OmniLight3D.new()
	_light.position.y = 0.5
	_light.omni_range = 3.5
	_light.shadow_enabled = false
	add_child(_light)
	visible = false


func set_state(color: Color, strength: float) -> void:
	_color = color
	_target = strength


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _target, delta * 1.5)
	visible = _shown > 0.01
	if not visible:
		return
	_t += delta
	var pulse := 0.8 + 0.2 * sin(_t * lerpf(2.0, 6.0, _shown))  # faster the deeper the state
	_mat.albedo_color = Color(_color.r * 1.6, _color.g * 1.6, _color.b * 1.6, (0.3 + 0.5 * _shown) * pulse)
	_light.light_color = _color
	_light.light_energy = 1.4 * _shown * pulse
