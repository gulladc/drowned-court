// Floor wedge used for the hero's swing arc and enemy cone telegraphs.
// Pixel-quantized so edges and the dithered fill match the pixel art. Local +X is the facing direction.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.8, 0.12, 0.16, 1.0);
uniform float half_arc = 0.96;
uniform float reach = 2.6;
uniform float flash = 0.0;
uniform float edge_alpha = 0.55;
uniform float fill_strength = 0.22;
uniform float progress = 1.0;
uniform float pixel_size = 0.0625;
uniform float rim_strength = 1.0;
uniform float solid_fill = 0.0;  // 1 = smooth solid fill instead of the dither
uniform float fill_alpha = 0.22;
uniform float line_only = 0.0;  // 1 = just a thin arc with a centre chevron (hero swing indicator)

varying vec3 local_pos;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 g = floor(local_pos.xz / pixel_size);
	vec2 pq = (g + 0.5) * pixel_size / reach;
	float r = length(pq);
	float a = abs(atan(pq.y, pq.x));
	if (line_only > 0.5) {
		float th = 1.5 * pixel_size / reach;
		float line = step(abs(r - 0.92), th) * step(a, half_arc);
		float a_chev = 0.24;
		float tip_r = 0.92 + 0.08 * (1.0 - a / a_chev);
		float chev = step(abs(r - tip_r), th) * step(a, a_chev);
		float fade = mix(1.0, 0.35, a / half_arc);
		ALPHA = clamp(max(line * fade, chev) * edge_alpha * (1.0 + flash * 1.2), 0.0, 1.0);
		ALBEDO = mix(tint.rgb, vec3(1.0), flash * 0.5);
	} else {
		float inside = step(r, 1.0) * step(a, half_arc) * step(0.14, r);
		float thr = (BAYER[int(mod(g.x, 4.0)) + 4 * int(mod(g.y, 4.0))] + 0.5) / 16.0;
		float cover = fill_strength * mix(0.1, 1.0, r * r);
		float fill = step(thr, cover) * step(r, progress);
		float solid = step(r, progress) * fill_alpha;
		float fill_a = mix(fill * 0.55, solid, solid_fill);
		float rim = step(1.0 - 1.5 * pixel_size / reach, r) * step(0.35, fract(a * 14.0)) * rim_strength;
		// A full circle has no sides: without this, both edges meet at the back as a stray radial line.
		float side = step((half_arc - a) * r * reach, 1.5 * pixel_size) * (1.0 - step(3.13, half_arc));
		float front = step(abs(r - progress), pixel_size / reach) * step(progress, 0.999);
		float alpha = inside * max(max(fill_a, max(rim, side) * edge_alpha), front * min(1.0, edge_alpha * 1.4));
		alpha = clamp(alpha * (1.0 + flash * 1.2), 0.0, 1.0);
		ALBEDO = mix(tint.rgb, vec3(1.0), flash * 0.5);
		ALPHA = alpha;
	}
}
