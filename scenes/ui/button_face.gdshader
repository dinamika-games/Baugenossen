// Give a button some body (see Ui.dress): light from above (lighter at the
// top, darker at the bottom), a bevel along the edges, a fine grain of paper
// or wood, and, if asked, a strip of caution stripes along the bottom, as on a
// building site. Static: nothing moves. It shades everything the button draws
// (its board and its text), so it only shades, gently.
shader_type canvas_item;

// The size of the button, in pixels.
uniform vec2 size = vec2(220.0, 52.0);
uniform float grain = 0.05;
// How far inside the edge the caution strip lies, and how thick it is; 0 for
// none.
uniform float strip_inset = 0.0;
uniform float strip_height = 5.0;
uniform vec4 strip_yellow : source_color = vec4(0.96, 0.75, 0.16, 1.0);
uniform vec4 strip_black : source_color = vec4(0.16, 0.13, 0.1, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void fragment() {
	vec2 at = clamp(local, vec2(0.0), size);
	float light = 1.0 + 0.09 * (0.5 - at.y / size.y);
	// The bevel: a lit top edge and a shaded bottom edge.
	light += 0.1 * (1.0 - smoothstep(1.0, 6.0, at.y));
	light -= 0.1 * (1.0 - smoothstep(1.0, 6.0, size.y - at.y));
	// The grain: long fibres along the board, and a finer speckle.
	float fibres = noise(local * vec2(0.06, 0.7));
	float speckle = noise(local * 0.9);
	light += grain * ((fibres - 0.5) * 1.4 + (speckle - 0.5) * 0.6);
	COLOR.rgb *= light;

	if (strip_inset > 0.0) {
		float bottom = size.y - strip_inset;
		float inside = step(bottom - strip_height, local.y) * step(local.y, bottom)
			* step(strip_inset + 2.0, local.x) * step(local.x, size.x - strip_inset - 2.0);
		float stripe = step(0.5, fract((local.x + local.y) / 12.0));
		vec3 colour = mix(strip_yellow.rgb, strip_black.rgb, stripe);
		COLOR.rgb = mix(COLOR.rgb, colour * light, inside * 0.85 * step(0.01, COLOR.a));
	}
}
