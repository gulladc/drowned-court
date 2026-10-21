shader_type spatial;
// Still water in a run room's flooded pits (room_shape.gd): a dark surface that shows the room mirrored in it.
// `reflection` is what water_mirror.gd's camera under the surface renders; that camera's image is flipped left-right,
// so it is read at (1 - x, y) of the screen. Lit like the floor, so candles still glint on it.

uniform vec4 deep : source_color = vec4(0.015, 0.035, 0.045, 1.0);
uniform vec4 tint : source_color = vec4(0.62, 0.72, 0.78, 1.0);
uniform float strength = 0.75;
uniform sampler2D reflection : source_color, filter_nearest, repeat_disable;

void fragment() {
	vec3 mirrored = texture(reflection, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y)).rgb;
	ALBEDO = deep.rgb;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	EMISSION = mirrored * tint.rgb * strength;
}
