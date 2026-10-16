// HUD globe (health, Blood): a dark glass sphere filled from the bottom with a gently moving liquid.
// Quantized to a pixel grid so it sits with the pixel art.
shader_type canvas_item;

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform vec4 liquid : source_color = vec4(0.7, 0.08, 0.12, 1.0);
uniform vec4 glass : source_color = vec4(0.03, 0.02, 0.04, 0.85);
uniform vec4 rim : source_color = vec4(0.42, 0.36, 0.3, 1.0);
uniform float pixels = 40.0;  // pixel grid across the globe's width

void fragment() {
	vec2 uv = (floor(UV * pixels) + 0.5) / pixels;
	vec2 p = uv * 2.0 - 1.0;  // -1..1, +y is down
	float r = length(p);
	float px = 2.0 / pixels;
	if (r > 1.0) {
		COLOR = vec4(0.0);
	} else if (r > 1.0 - 1.5 * px) {
		COLOR = rim;
	} else {
		float wave = (fill > 0.0 && fill < 1.0) ? 0.035 * sin(p.x * 5.0 + TIME * 1.8) : 0.0;
		float level = 1.0 - 2.0 * fill + wave;  // liquid where p.y is below this line
		vec3 col = glass.rgb;
		float a = glass.a;
		if (p.y > level) {
			col = liquid.rgb * (0.5 + 0.5 * (1.0 - r * r));  // darker toward the glass
			if (p.y < level + 1.5 * px) {
				col = mix(col, vec3(1.0), 0.25);  // the surface catches the light
			}
			a = 1.0;
		}
		// A thin crescent of light on the glass, upper left.
		float hl = length(p - vec2(-0.12, -0.1));
		if (hl > 0.7 && hl < 0.7 + 1.5 * px && p.x < -0.2 && p.y < -0.2) {
			col = mix(col, vec3(1.0), 0.22);
			a = max(a, 0.9);
		}
		COLOR = vec4(col, a);
	}
}
