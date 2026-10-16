// Contracting ring drawn on the floor around the stare's target. It shrinks onto the hero as the stare charges,
// so "it is about to land on me" reads even when the floor is covered in sigils. A dark ring under the bright one
// keeps it visible on pale decals. Local XY is the ring plane (the quad is laid flat).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.75, 0.45, 1.0, 1.0);
uniform float charge = 0.0;
uniform float locked = 0.0;
uniform float outer = 1.5;  // radius (m) the ring starts at
uniform float inner = 0.5;  // radius (m) it ends at

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX.xy;
}

void fragment() {
	float r = length(local_pos);
	float ring_r = mix(outer, inner, charge);
	float d = abs(r - ring_r);
	float line = 1.0 - smoothstep(0.03, 0.07, d);
	float shadow = (1.0 - smoothstep(0.07, 0.16, d)) * (1.0 - line);
	float ang = atan(local_pos.y, local_pos.x);
	// Eight ticks pointing inward, spinning faster as the stare charges.
	float tick = step(0.55, fract((ang / 6.28318) * 8.0 + TIME * (0.15 + charge * 0.6)));
	tick *= step(ring_r - 0.22, r) * step(r, ring_r);
	float fill = (1.0 - smoothstep(inner, outer, r)) * 0.0;
	float a = max(line, tick * 0.8) * (0.55 + 0.45 * charge);
	a = mix(a, max(line, 0.9 * (1.0 - smoothstep(0.0, 0.1, abs(r - inner)))), locked);
	vec3 col = mix(tint.rgb, vec3(1.0), 0.4 + 0.5 * charge + 0.4 * locked);
	vec3 rgb = mix(vec3(0.04, 0.02, 0.09), col, step(0.001, a));
	ALBEDO = rgb;
	ALPHA = clamp(max(a, shadow * 0.7 * (0.5 + charge)) + fill, 0.0, 1.0);
}
