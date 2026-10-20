shader_type spatial;
// A shaft of light falling through a Manor window (manor_map.gd): an additive sheet, brightest at the window (UV.y 0)
// and fading toward the floor, soft at its sides, with slow drifting streaks so it reads as light through dust.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.32, 0.28, 1.0);
uniform float strength = 0.35;
uniform float streaks = 7.0;
uniform float drift = 0.05;
uniform float seed = 0.0;

void fragment() {
	float along = 1.0 - smoothstep(0.05, 1.0, UV.y) * 0.85;
	float near = smoothstep(0.0, 0.06, UV.y);
	float side = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
	float s = 0.65 + 0.35 * sin((UV.x * streaks + seed) * 6.2832 + TIME * drift * 6.2832);
	s *= 0.8 + 0.2 * sin((UV.x * streaks * 2.3 - seed) * 6.2832 - TIME * drift * 4.0);
	ALBEDO = tint.rgb * strength * along * near * side * s;
}
