// Build around the button under a hand while the hand holds still to click it
// (see hand_cursor.gd): yellow-and-black caution tape is laid around the
// button, clockwise from the top left, and closes at the click; its stripes
// march. Inside, bricks are laid row by row from the bottom, one after the
// other, each dropping into place. The rectangle is the button grown by
// [margin] on every side, so that the tape has room.
shader_type canvas_item;

uniform vec4 tape_yellow : source_color = vec4(1.0, 0.8, 0.12, 1.0);
uniform vec4 tape_black : source_color = vec4(0.11, 0.1, 0.09, 1.0);
uniform vec4 brick_colour : source_color = vec4(0.76, 0.35, 0.2, 1.0);
// How far the dwell is, from 0 (the hand just came) to 1 (the click).
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// The size of the rectangle, in pixels.
uniform vec2 size = vec2(400.0, 100.0);
uniform float margin = 18.0;
uniform float radius = 10.0;
// 0 holds the stripes and the bricks still (reduced motion).
uniform float motion = 1.0;

const float TAPE_GAP = 3.0;
const float TAPE_WIDTH = 11.0;
const vec2 BRICK = vec2(30.0, 13.0);
const float BRICK_ALPHA = 0.3;

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Where along the edge of the box the point lies, from 0 at the top left,
// clockwise, to 1 back there.
float along_edge(vec2 p, vec2 h) {
	float perimeter = 4.0 * (h.x + h.y);
	float s;
	if (h.y - abs(p.y) < h.x - abs(p.x)) {
		s = p.y < 0.0 ? p.x + h.x : 2.0 * h.x + 2.0 * h.y + (h.x - p.x);
	} else {
		s = p.x > 0.0 ? 2.0 * h.x + (p.y + h.y) : 4.0 * h.x + 2.0 * h.y + (h.y - p.y);
	}
	return clamp(s / perimeter, 0.0, 1.0);
}

vec4 over(vec4 below, vec4 above) {
	float alpha = above.a + below.a * (1.0 - above.a);
	if (alpha <= 0.0) {
		return vec4(0.0);
	}
	vec3 rgb = (above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / alpha;
	return vec4(rgb, alpha);
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 h = size * 0.5 - margin;
	float d = rounded_box(p, h, radius);
	vec4 colour = vec4(0.0);

	// The bricks, inside: row by row from the bottom, each row left to right.
	float inside = 1.0 - smoothstep(-1.5, 0.0, d);
	if (inside > 0.0) {
		vec2 from_bottom = vec2(p.x + h.x, h.y - p.y);
		float rows = ceil(2.0 * h.y / BRICK.y);
		float row = floor(from_bottom.y / BRICK.y);
		float shift = mod(row, 2.0) * BRICK.x * 0.5;
		float column = floor((from_bottom.x + shift) / BRICK.x);
		float columns = ceil(2.0 * h.x / BRICK.x) + 1.0;
		// Which brick this is in the order of laying, and how far it came.
		float order = (row * columns + column) / (rows * columns);
		float laid = clamp((progress * 1.05 - order) * rows * columns / 1.5, 0.0, 1.0);
		// A brick drops into place: it comes from above as it is laid.
		float drop = (1.0 - laid) * BRICK.y * 0.8 * motion;
		vec2 in_brick = vec2(
			mod(from_bottom.x + shift, BRICK.x), mod(from_bottom.y - drop, BRICK.y));
		float mortar = step(2.0, in_brick.x) * step(2.0, in_brick.y);
		float shade = 0.9 + 0.2 * fract(sin(row * 12.9898 + column * 78.233) * 43758.5453);
		float alpha = BRICK_ALPHA * step(0.001, laid) * mortar * inside * min(laid * 3.0, 1.0);
		colour = vec4(brick_colour.rgb * shade, alpha);
	}

	// The caution tape, around the edge, laid as far as the dwell came.
	float tape = smoothstep(TAPE_GAP - 1.0, TAPE_GAP, d)
		* (1.0 - smoothstep(TAPE_GAP + TAPE_WIDTH - 1.0, TAPE_GAP + TAPE_WIDTH, d));
	if (tape > 0.0) {
		float where = along_edge(p, h);
		float stripe = fract((p.x - p.y) / 16.0 - TIME * 0.8 * motion);
		vec3 stripe_colour = mix(
			tape_yellow.rgb, tape_black.rgb, smoothstep(0.48, 0.52, stripe));
		float edge = 0.5 / (4.0 * (h.x + h.y));
		float laid = 1.0 - smoothstep(progress - edge, progress + edge, where);
		// The track ahead shows faintly; the head of the tape shines.
		float head = exp(-abs(where - progress) * 300.0) * step(0.001, progress);
		vec4 strip = vec4(stripe_colour, tape * mix(0.18, 1.0, laid));
		strip.rgb = mix(strip.rgb, vec3(1.0, 0.97, 0.85), head * 0.8);
		strip.a = max(strip.a, tape * head);
		colour = over(colour, strip);
	}

	// A thin dark outline on the tape, so that it reads on any background.
	float outline = exp(-abs(d - TAPE_GAP) / 0.8) + exp(-abs(d - TAPE_GAP - TAPE_WIDTH) / 0.8);
	colour = over(colour, vec4(tape_black.rgb, clamp(outline, 0.0, 1.0) * 0.6 * step(0.001, progress)));

	COLOR = colour;
}
