// Floor/air ribbon for Witness stares. The quad's local X is across the line, local Y runs along it
// (the +Y end is the target). Two layers keep it readable over busy floor decals: a dark outline that
// separates it from bright sigils, and moving chevrons that point from the Witness toward the target.
// Dashed while the aim can still change, solid white-hot once it has locked.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.75, 0.45, 1.0, 1.0);
uniform float half_width = 0.3;
uniform float line_length = 10.0;
uniform float charge = 0.0;  // 0..1, how close the stare is to landing
uniform float locked = 0.0;  // 1 once the aim has locked
uniform float dashed = 0.0;  // 1 = broken line until locked (projectile aim lines)
uniform float pixel_size = 0.0625;
uniform float lock_white = 1.0;  // how white-hot the locked line gets (wide lanes use less)
uniform float lock_alpha = 0.95;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX.xy;
}

void fragment() {
	float across = abs(local_pos.x) / half_width;
	float along = (floor((local_pos.y + line_length * 0.5) / pixel_size) + 0.5) * pixel_size;
	float pulse = 0.8 + 0.2 * sin(TIME * (8.0 + charge * 22.0));
	// Chevrons run from the Witness toward the target and speed up as the stare charges.
	float chev_phase = along * 1.4 - TIME * (2.5 + charge * 5.0) - across * 0.45;
	float chev = smoothstep(0.35, 0.55, fract(chev_phase));
	float dash = mix(1.0, step(0.35, fract(along * 2.2 - TIME * 3.0)), dashed * (1.0 - locked));
	float outline = smoothstep(0.62, 0.8, across) * (1.0 - smoothstep(0.95, 1.0, across));
	float body = 1.0 - smoothstep(0.78, 0.9, across);
	float core = 1.0 - smoothstep(0.12, 0.28, across);
	float end_fade = smoothstep(0.0, 0.6, along) * smoothstep(0.0, 0.6, line_length - along);
	vec3 hot = mix(tint.rgb, vec3(1.0), (0.35 + 0.45 * charge) * mix(0.45, 1.0, lock_white));
	vec3 col = mix(tint.rgb * 0.8, hot, chev * 0.7 + core * 0.6);
	col = mix(col, vec3(1.0), locked * (0.55 + 0.4 * core) * lock_white);
	float a_body = body * (0.28 + 0.4 * charge + 0.3 * chev) * pulse;
	a_body = mix(a_body, body * lock_alpha, locked);
	vec3 dark = vec3(0.04, 0.02, 0.09);
	float a_out = outline * mix(0.55, 0.85, charge);
	vec3 rgb = mix(dark, col, clamp(a_body / max(a_body + a_out, 0.001), 0.0, 1.0));
	ALBEDO = rgb;
	ALPHA = clamp(max(a_body, a_out), 0.0, 1.0) * dash * end_fade;
}
