extends CanvasLayer
## Screen distortion that grows as sanity falls: a slow warp, colour fringing toward the edges and a faint sickly
## pulse. Sits under the HUD (layer 0) so the interface stays readable. Intensity 0 hides it entirely.

var _mat: ShaderMaterial
var _rect: ColorRect


func _ready() -> void:
	layer = 0
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity = 0.0;
uniform float pulse = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float edge = dot(c, c);
	vec2 wob = vec2(sin(uv.y * 16.0 + TIME * 1.6), cos(uv.x * 12.0 + TIME * 1.2)) * 0.004 * intensity;
	vec2 off = c * (0.01 + edge * 0.08) * intensity * (1.0 + pulse);
	float r = texture(screen_tex, uv + wob + off).r;
	float g = texture(screen_tex, uv + wob).g;
	float b = texture(screen_tex, uv + wob - off).b;
	vec3 col = vec3(r, g, b);
	col = mix(col, col * vec3(0.85, 1.05, 0.9), intensity * 0.5);
	COLOR = vec4(col, 1.0);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_rect.material = _mat
	add_child(_rect)
	_rect.visible = false


## `intensity` 0..1 from sanity; `pulse` is a short extra kick (a Witness gaze, a pact taken).
func set_intensity(intensity: float, pulse: float) -> void:
	_rect.visible = intensity > 0.01
	_mat.set_shader_parameter("intensity", intensity)
	_mat.set_shader_parameter("pulse", pulse)
