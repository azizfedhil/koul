shader_type canvas_item;
// A burning fuse round the challenge button: what is left of it is the time left.
uniform float left = 1.0;
uniform vec2 box = vec2(398.0, 70.0);

void fragment() {
	vec2 p = floor(UV * box / 2.0) * 2.0 + 1.0;
	vec4 d = vec4(p.y, box.x - p.x, box.y - p.y, p.x); // top, right, bottom, left
	float edge = min(min(d.x, d.y), min(d.z, d.w));
	float s = 2.0 * box.x + box.y + (box.y - p.y);
	if (edge == d.x) { s = p.x; }
	else if (edge == d.y) { s = box.x + p.y; }
	else if (edge == d.z) { s = box.x + box.y + (box.x - p.x); }
	float total = 2.0 * (box.x + box.y);
	vec4 look = vec4(0.0);
	if (edge < 4.0) {
		look = s / total < left ? vec4(0.93, 0.76, 0.45, 1.0) : vec4(0.12, 0.08, 0.06, 0.75);
	}
	float spark = abs(s - left * total);
	if (spark < 9.0 && edge < 8.0) {
		float f = 0.5 + 0.5 * sin(TIME * 30.0 + p.x * 1.7 + p.y * 2.3);
		look = vec4(mix(vec3(1.0, 0.35, 0.05), vec3(1.0, 0.92, 0.5), f), 1.0);
	}
	COLOR = look;
}
